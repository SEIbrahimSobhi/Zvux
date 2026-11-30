; ============================================================================
;  ZVUX / Stage-0 bootstrap compiler  --  Milestone 1 (v0.1)
;  Author of language: Ibrahim Sobhi (Hacker Z24)
;
;  Built from scratch. No libc. No LLVM. No external backend.
;  This single file is assembled with:  nasm -fbin stage0.asm -o zvux0
;  The output is a complete ELF64 x86-64 executable: the ELF header and
;  program header are emitted by NASM itself, so no linker is used either.
;
;  Language accepted at this milestone:
;      let name = expr
;      print(expr)        -> decimal signed 32-bit value + '\n' (raw write)
;      exit(expr)         -> raw exit syscall
;      expr: integer literals, identifiers, + - * / %, parentheses
;      comments: // ... end of line ; no semicolons required
;
;  Every generated program is a hand-built ELF64 with one PT_LOAD segment.
; ============================================================================

BITS 64
default abs              ; silence NASM implicit-ABS deprecation warning
ORG 0x400000

; ---------------------------------------------------------------------------
; ELF64 header (64 bytes) + two program headers (2 * 56 bytes)
;
; The first PT_LOAD is R|X and contains the compiler itself.  The second
; PT_LOAD is R|W and is a scratch mapping used only to keep the handwritten
; ELF layout uniform with the programs we emit for .zx files.  All real
; compiler storage comes from mmap(), not from this segment.
; ---------------------------------------------------------------------------
elf_header:
    db 0x7F, 'E', 'L', 'F'      ; e_ident[0..3]  magic
    db 2                        ; EI_CLASS   = ELFCLASS64
    db 1                        ; EI_DATA    = ELFDATA2LSB
    db 1                        ; EI_VERSION = EV_CURRENT
    db 0                        ; EI_OSABI   = SYSV
    dq 0                        ; EI_PAD (8 zero bytes) -> 16 bytes total
    dw 2                        ; e_type     = ET_EXEC
    dw 0x3E                     ; e_machine  = EM_X86_64
    dd 1                        ; e_version
    dq _start                   ; e_entry    = 0x4000B0
    dq phdr - $$                ; e_phoff    = 0x40
    dq 0                        ; e_shoff    = none
    dd 0                        ; e_flags
    dw 64                       ; e_ehsize
    dw 56                       ; e_phentsize
    dw 2                        ; e_phnum
    dw 64                       ; e_shentsize
    dw 0                        ; e_shnum
    dw 0                        ; e_shstrndx

phdr:
    dd 1                        ; p_type  = PT_LOAD
    dd 5                        ; p_flags = PF_R | PF_X
    dq 0                        ; p_offset
    dq $$                       ; p_vaddr = 0x400000
    dq $$                       ; p_paddr
    dq file_end - $$            ; p_filesz
    dq file_end - $$            ; p_memsz
    dq 0x1000                   ; p_align

phdr2:
    dd 1                        ; p_type  = PT_LOAD
    dd 6                        ; p_flags = PF_R | PF_W
    dq 0                        ; p_offset (same file page, harmless)
    dq 0x500000                 ; p_vaddr (scratch; never overlaps compiler data)
    dq 0x500000                 ; p_paddr
    dq 0x1000                   ; p_filesz
    dq 0x10000                  ; p_memsz
    dq 0x1000                   ; p_align

; ---------------------------------------------------------------------------
; Arena layout (allocated once with mmap syscall 9)
; ---------------------------------------------------------------------------
%define ARENA_SOURCE   0x00000000      ; 1 MiB source text
%define ARENA_TOKENS   0x00100000      ; 1 MiB = 32768 tokens * 32 bytes
%define ARENA_SYMS     0x00200000      ; 128 KiB = 4096 symbols * 32 bytes
%define ARENA_FUNCS    0x00220000      ; 16 KiB = 512 function records * 32 bytes
%define ARENA_FTYPE    0x00224000      ; 4 KiB  = one return-type byte per function
%define ARENA_STRUCTS  0x00225000      ; 44 KiB = struct descriptor table
%define ARENA_DATA     0x00230000      ; 832 KiB static data + heap image for .zx
%define ARENA_CODE     0x00300000      ; 2 MiB emitted x86-64 bytes
%define ARENA_PATCHES  0x00500000      ; 384 KiB = 16384 patches * 24 bytes
%define ARENA_ELF      0x00560000      ; 256 bytes output ELF header+phdr
%define ARENA_GLOBALS  0x00561000      ; globals + label table
%define ARENA_CONSTS   0x00700000      ; 8 KiB = 512 const records * 16 bytes
%define ARENA_SIZE     0x00800000      ; 8 MiB total

%define G_BASE         0x00561000

%define G_SRC_LEN      G_BASE+0
%define G_TOK_COUNT    G_BASE+8
%define G_TOK_POS      G_BASE+16
%define G_CODE_LEN     G_BASE+24
%define G_PATCH_CNT    G_BASE+32
%define G_SYM_COUNT    G_BASE+40
%define G_LINE         G_BASE+48
%define G_COL          G_BASE+56
%define G_OFF          G_BASE+64
%define G_ARGC         G_BASE+72
%define G_ARGV         G_BASE+80
%define G_IN           G_BASE+88
%define G_OUT          G_BASE+96
%define G_FD           G_BASE+104
%define G_TMP          G_BASE+112
%define G_FUNC_COUNT   G_BASE+120
%define G_LABELS       G_BASE+1024      ; M7.5: 128 labels * 8 bytes (16..127 for fn)
%define G_LAST_PATCH   G_BASE+640
%define G_IN_FUNC      G_BASE+648
%define G_PATCH_A      G_BASE+656
%define G_PATCH_B      G_BASE+664
%define G_LOOP_START   G_BASE+672
%define G_PARAM_IDX    G_BASE+680
%define G_PARAM_CNT    G_BASE+688
%define G_FOR_STEP_POS G_BASE+696
%define G_FOR_AFTER_POS G_BASE+704
%define G_ARG_COUNT    G_BASE+712
%define G_CALL_HASH    G_BASE+720
%define G_DATA_LEN     G_BASE+728
%define G_EXPR_TYPE    G_BASE+736
%define G_EXTRA_A      G_BASE+744
%define G_EXTRA_B      G_BASE+752
%define G_EXTRA_C      G_BASE+760
%define G_EXTRA_D      G_BASE+768
%define G_EXPR_AUX     G_BASE+776
%define G_SLOT_COUNT   G_BASE+784
%define G_STRUCT_COUNT G_BASE+792
%define G_STR_LEN      G_BASE+800
%define G_EXPR_BASE    G_BASE+808
%define G_LET_HASH     G_BASE+816
%define G_FIELD_STRUCT G_BASE+824
%define G_FIELD_HASH   G_BASE+832
%define G_ERR_TOK      G_BASE+840
%define G_ERR_LEN      G_BASE+848
%define G_CONST_COUNT  G_BASE+856
%define G_LET_TYPED    G_BASE+864
%define G_CONST_HASH   G_BASE+872
%define G_TARGET       G_BASE+880
%define G_DATA_VADDR   G_BASE+888
%define G_HEAP_OFFSET  G_BASE+896
%define G_BOUNDS_MSG   G_BASE+904
%define G_LIT_STRUCT   G_BASE+912       ; struct literal survives nested field reads
%define G_LIT_BASE     G_BASE+920       ; struct literal base slot survives parse_expr

; Token layout: 32 bytes
%define TK_KIND        0               ; u64
%define TK_VAL         8               ; u64 (integer value or name hash)
%define TK_LINE        16              ; u32
%define TK_COL         20              ; u32
%define TK_OFF         24              ; u32
%define TK_LEN         28              ; u32

; Token kinds
%define TK_EOF         0
%define TK_INT         1
%define TK_IDENT       2
%define TK_PLUS        3
%define TK_MINUS       4
%define TK_STAR        5
%define TK_SLASH       6
%define TK_PCT         7
%define TK_LPAREN      8
%define TK_RPAREN      9
%define TK_LET         10
%define TK_PRINT       11
%define TK_EXIT        12
%define TK_EQ          13
%define TK_FN          14
%define TK_RETURN      15
%define TK_TRUE        16
%define TK_FALSE       17
%define TK_LBRACE      18
%define TK_RBRACE      19
%define TK_SEMI        20
%define TK_COMMA       21
%define TK_COLON       22
%define TK_ARROW       23
%define TK_EQEQ        24
%define TK_NE          25
%define TK_LT          26
%define TK_GT          27
%define TK_LE          28
%define TK_GE          29
%define TK_ANDAND      30
%define TK_OROR        31
%define TK_BANG        32
%define TK_IF          33
%define TK_ELSE        34
%define TK_WHILE       35
%define TK_FOR         36
%define TK_STR         37
%define TK_LBRACKET    38
%define TK_RBRACKET    39
%define TK_AMP         40
%define TK_DOT         41
%define TK_STRUCT      42
%define TK_LENKW       43
%define TK_CONST       44
%define TK_NULL        45
%define TK_MATCH      46
%define TK_FATARROW   47
%define TK_PIPE       48
%define TK_CARET      49
%define TK_TILDE      50
%define TK_SHL        51
%define TK_SHR        52

; Expression/symbol types (stored in G_EXPR_TYPE and symbol record +16)
%define TY_INT         0
%define TY_STR         1
%define TY_ARRAY       2
%define TY_SLICE       3
%define TY_PTR         4
%define TY_STRUCT      5
%define TY_RESULT      6

; Struct table: 128 bytes per record, up to 32 structs, 6 fields each
%define ST_SIZE        128
%define ST_HASH        0
%define ST_COUNT       8
%define ST_FIELDS      16              ; 16 bytes per field: hash(8), slot offset(8)

; FNV-1a 64 hashes of the keywords
%define HASH_LET       0x127284191dcc577a
%define HASH_PRINT     0x2f0792248c7d6068
%define HASH_EXIT      0xe79e4d608e807965
%define HASH_FN        0x08985a07b541d4f5
%define HASH_RETURN    0xc5c7b983377cad5f
%define HASH_TRUE      0x5b5c98ef514dbfa5
%define HASH_FALSE     0xb5fae2c14238b978
%define HASH_IF        0x08b73007b55c3e26
%define HASH_ELSE      0x07f2b6c605332dd30
%define HASH_WHILE     0xce87a3885811296e
%define HASH_FOR       0xdcb27818fed9da90
%define HASH_STRUCT    0xc318a9d898991720
%define HASH_LEN       0x12726a191dcc2b4c
%define HASH_CONST     0x65c9718e19e3df34
%define HASH_NULL      0x5b9bc4ba528108e4
%define HASH_MATCH     0xc3bfe3a4fe4c13f6
%define HASH_WRITE     0xb93a12b0d06caefc
%define HASH_READ      0x4ce6531fbfddd605
%define HASH_OPEN      0xf84f97b4633670e9
%define HASH_CLOSE     0x9ec2699513c0f9c3
%define HASH_GETPID    0xfa53d71e58427c00
%define HASH_TIME      0x1e5485ef2e9f9384
%define HASH_SYSCALL   0x5d8b55f60b2507ba

; Patch entry: 24 bytes
%define P_IMM          0               ; u64 code offset of rel32 immediate
%define P_TARGET       8               ; u64 direct target code offset
%define P_LABEL        16              ; u64 label index (0 = use P_TARGET)

; Label indexes
%define LBL_MAIN       1
%define LBL_PRINT      2
%define LBL_SIGN_DONE  3
%define LBL_LOOP       4
%define LBL_DONE       5
%define LBL_NOSIGN     6
%define LBL_WRITE      7
%define LBL_PRINT_STR  8               ; 8..15 reserved for builtins
%define LBL_ALLOC      9
%define LBL_ALLOC_ZERO 10
%define LBL_BOUNDS    11               ; runtime index-out-of-bounds trap (builtin slot)

%define DATA_VADDR     0x800000
%define TARGET_ELF     0
%define TARGET_PE      1

; Fixed data offsets used by the PE32+ import table (kept out of string data).
%define PE_RVA_CODE    0x1000
%define PE_RVA_DATA    0x2000
%define PE_IAT_GETSTD  0
%define PE_IAT_WRITE   8
%define PE_IAT_EXIT    16
%define PE_STDOUT_SLOT 24
%define PE_OFT         32
%define PE_HINT_GETSTD 64
%define PE_HINT_WRITE  80
%define PE_HINT_EXIT   92
%define PE_DLLNAME     192
%define PE_IMPORT_DESC 128
%define PE_HEAP        512

; ---------------------------------------------------------------------------
; Emitter macros -- these emit bytes into the generated program's CODE buffer
; ---------------------------------------------------------------------------
%macro EB 1                             ; emit one byte from immediate
    mov al, %1
    call emit_byte
%endmacro

%macro E4 1                             ; emit one dword from immediate/register
    mov eax, %1
    call emit_dword
%endmacro

%macro PATCH_LABEL 1                    ; patch last emitted rel32 to label
    mov rax, %1
    xor rcx, rcx
    call add_patch
%endmacro

%macro CALL_LABEL 1
    EB 0xE8
    E4 0
    PATCH_LABEL %1
%endmacro

%macro JMP_LABEL 1
    EB 0xE9
    E4 0
    PATCH_LABEL %1
%endmacro

%macro JCC_LABEL 2                      ; second opcode (0x84/0x85/0x89), label
    EB 0x0F
    EB %1
    E4 0
    PATCH_LABEL %2
%endmacro

; ===========================================================================
; ENTRY POINT OF zvux0
; ===========================================================================
_start:
    ; At ELF entry the kernel places argc at [rsp] and argv at [rsp+8].
    ; Registers rdi/rsi are NOT initialised by the kernel (that is done by libc
    ; crt before calling main, which we deliberately do not use).
    pop r12                             ; argc
    mov r13, rsp                        ; argv (array starts at old rsp+8)
    call stage0_main                    ; never returns

; ===========================================================================
; MAIN DRIVER
; ===========================================================================
stage0_main:
    ; --- allocate the arena -------------------------------------------------
    mov eax, 9                          ; sys_mmap
    xor rdi, rdi                        ; addr = NULL
    mov rsi, ARENA_SIZE                 ; length
    mov edx, 3                          ; PROT_READ|PROT_WRITE
    mov r10, 0x22                       ; MAP_PRIVATE|MAP_ANONYMOUS
    mov r8, -1                          ; fd = -1
    xor r9d, r9d                        ; offset = 0
    syscall
    cmp rax, -4095
    ja mmap_failed
    mov r15, rax                        ; r15 = arena base (never clobbered)

    ; --- recover argc/argv saved in callee-saved registers by _start ---------
    mov rdi, r12                        ; argc
    mov rsi, r13                        ; argv
    mov [r15+G_ARGV], rsi
    mov [r15+G_ARGC], rdi

    ; --- parse CLI: zvux0 input.zx [-o output] [-t elf|pe] ------------------
    lea rax, [default_out]
    mov [r15+G_OUT], rax
    mov qword [r15+G_IN], 0
    mov qword [r15+G_TARGET], TARGET_ELF
    mov r11, [r15+G_ARGC]
    mov r12, [r15+G_ARGV]
    xor r10, r10                        ; argv index
.cli_loop:
    inc r10
    cmp r10, r11
    jge .cli_done
    mov rax, r10
    shl rax, 3
    add rax, r12
    mov rbx, [rax]                      ; current argument
    cmp byte [rbx], '-'
    jne .cli_input
    mov rdi, rbx
    lea rsi, [dash_o]
    call strcmp
    test rax, rax
    jz .cli_out
    mov rdi, rbx
    lea rsi, [dash_t]
    call strcmp
    test rax, rax
    jz .cli_target
    jmp usage_error
.cli_input:
    cmp qword [r15+G_IN], 0
    jne usage_error
    mov [r15+G_IN], rbx
    jmp .cli_loop
.cli_out:
    inc r10
    cmp r10, r11
    jge usage_error
    mov rax, r10
    shl rax, 3
    add rax, r12
    mov rax, [rax]
    mov [r15+G_OUT], rax
    jmp .cli_loop
.cli_target:
    inc r10
    cmp r10, r11
    jge usage_error
    mov rax, r10
    shl rax, 3
    add rax, r12
    mov rbx, [rax]                      ; "elf" or "pe"
    mov rdi, rbx
    lea rsi, [target_elf]
    call strcmp
    test rax, rax
    jz .cli_elf
    mov rdi, rbx
    lea rsi, [target_pe]
    call strcmp
    test rax, rax
    jz .cli_pe
    mov rbx, msg_target
    mov r12, msg_target.len
    call fatal
.cli_elf:
    mov qword [r15+G_TARGET], TARGET_ELF
    jmp .cli_loop
.cli_pe:
    mov qword [r15+G_TARGET], TARGET_PE
    jmp .cli_loop
.cli_done:
    cmp qword [r15+G_IN], 0
    je usage_error

    ; Target-dependent data layout. ELF keeps the old 0x401000/offset-0 layout;
    ; PE puts data at 0x402000 and reserves 512 bytes for the import table.
    cmp qword [r15+G_TARGET], TARGET_PE
    jne .layout_elf
    mov qword [r15+G_DATA_VADDR], 0x402000
    mov qword [r15+G_HEAP_OFFSET], PE_HEAP
    mov qword [r15+G_DATA_LEN], PE_HEAP+8
    jmp .layout_ready
.layout_elf:
    mov qword [r15+G_DATA_VADDR], DATA_VADDR
    mov qword [r15+G_HEAP_OFFSET], 0
    ; data[0]=bump pointer, data[8]=argc, data[16]=argv, strings start at 24
    mov qword [r15+G_DATA_LEN], 24
.layout_ready:
    cmp qword [r15+G_TARGET], TARGET_PE
    jne .no_pe_data
    call init_pe_data
.no_pe_data:
    mov qword [r15+G_BOUNDS_MSG], -1 ; lazy runtime bounds message

    ; --- read source file ---------------------------------------------------
    mov rdi, [r15+G_IN]
    xor esi, esi                        ; O_RDONLY
    xor edx, edx
    mov eax, 2                          ; sys_open
    syscall
    cmp rax, -4095
    ja open_failed
    mov [r15+G_FD], rax
    mov rdi, rax
    lea rsi, [r15+ARENA_SOURCE]
    mov rdx, 0x000FFFFF
    xor eax, eax                        ; sys_read
    syscall
    cmp rax, -4095
    ja read_failed
    mov [r15+G_SRC_LEN], rax
    mov rdi, [r15+G_FD]
    mov eax, 3                          ; sys_close
    syscall
    lea rsi, [r15+ARENA_SOURCE]
    mov rdx, [r15+G_SRC_LEN]
    mov byte [rsi+rdx], 0               ; NUL terminate

    ; --- initial line/column state ------------------------------------------
    mov qword [r15+G_LINE], 1
    mov qword [r15+G_COL], 1
    mov qword [r15+G_OFF], 0
    mov qword [r15+G_ERR_TOK], 0
    mov qword [r15+G_ERR_LEN], 1
    mov qword [r15+G_CONST_COUNT], 0
    mov qword [r15+G_LET_TYPED], 0

    ; --- lex the whole source ------------------------------------------------
    call lex_source

    ; --- first pass: register struct layouts and function labels --------------
    call register_structs
    call register_functions

    ; --- emit generated program ---------------------------------------------
    ; _start of the GENERATED program (15 bytes):
    ;   e8 rel32        call main
    ;   48 89 c7        mov rdi,rax
    ;   b8 3c000000     mov eax,60
    ;   0f 05           syscall
    cmp qword [r15+G_TARGET], TARGET_PE
    je .entry_pe
    ; Save the kernel-provided argc/argv in data[8]/data[16] so the
    ; generated program can call argc() and argv(i).
    EB 0x5F                             ; pop rdi  -> argc
    EB 0x48
    EB 0x89
    EB 0xE6                             ; mov rsi,rsp -> argv
    EB 0x48
    EB 0x89
    EB 0x3C
    EB 0x25
    mov eax, DATA_VADDR+8
    call emit_dword                     ; mov [data+8],rdi
    EB 0x48
    EB 0x89
    EB 0x34
    EB 0x25
    mov eax, DATA_VADDR+16
    call emit_dword                     ; mov [data+16],rsi
    EB 0xE8
    E4 0
    mov rax, LBL_MAIN
    xor rcx, rcx
    call add_patch                      ; filled after main is emitted
    EB 0x48
    EB 0x89
    EB 0xC7
    EB 0xB8
    E4 60
    EB 0x0F
    EB 0x05
    jmp .entry_done
.entry_pe:
    call emit_pe_entry
.entry_done:

    ; main prologue: push rbp / mov rbp,rsp / sub rsp (64 locals)
    mov rax, LBL_MAIN
    call set_label
    EB 0x55
    EB 0x48
    EB 0x89
    EB 0xE5
    EB 0x48
    EB 0x81
    EB 0xEC
    mov eax, 0x200
    cmp qword [r15+G_TARGET], TARGET_PE
    jne .prologue_ok
    mov eax, 0x208                      ; keep Win64 calls 16-byte aligned
.prologue_ok:
    E4 eax

    mov qword [r15+G_SYM_COUNT], 0
    mov qword [r15+G_SLOT_COUNT], 0
    mov qword [r15+G_TOK_POS], 0
    call cur_tok
    mov r13, rax                        ; r13 = current token pointer
    mov [r15+G_ERR_TOK], r13

    call parse_program

    ; main epilogue
    EB 0xC9                             ; leave
    EB 0xC3                             ; ret

    ; --- emit every fn body --------------------------------------------------
    call emit_functions

    ; --- the built-in print routine -----------------------------------------
    mov rax, LBL_PRINT
    call set_label
    call emit_print_routine

    mov rax, LBL_PRINT_STR
    call set_label
    call emit_print_str_routine

    mov rax, LBL_ALLOC
    call set_label
    call emit_alloc_routine

    mov rax, LBL_ALLOC_ZERO
    call set_label
    call emit_alloc_zero_routine

    ; --- runtime bounds trap ----------------------------------------------
    mov rax, LBL_BOUNDS
    call set_label
    call emit_bounds_routine

    ; --- resolve every rel32 patch ------------------------------------------
    call resolve_patches

    ; --- build ELF64 and write it to disk ------------------------------------
    call write_output

    ; --- done ---------------------------------------------------------------
    mov edi, 0
    mov eax, 60
    syscall

; ===========================================================================
; LEXER
; ===========================================================================
hex_digit_value:                        ; al = char -> rax = 0..15 or -1
    cmp al, '0'
    jb .no
    cmp al, '9'
    ja .letters
    sub eax, '0'
    ret
.letters:
    cmp al, 'A'
    jb .no
    cmp al, 'F'
    ja .lower
    sub eax, 0x37                       ; 'A' - 10
    ret
.lower:
    cmp al, 'a'
    jb .no
    cmp al, 'f'
    ja .no
    sub eax, 0x57                       ; 'a' - 10
    ret
.no:
    mov rax, -1
    ret


lex_source:
    lea r10, [r15+ARENA_SOURCE]         ; r10 = cursor
    mov r11, 1                          ; r11 = line
    mov r12, 1                          ; r12 = column
.loop:
    mov al, [r10]
    test al, al
    jz .eof

    ; whitespace
    cmp al, ' '
    je .space
    cmp al, 9
    je .space
    cmp al, 13
    je .space
    cmp al, 10
    je .newline

    ; string literal: "abc\n" -- decoded bytes go straight into the data image
    cmp al, '"'
    je .string

    ; comment: //
    cmp al, '/'
    jne .not_slash
    cmp byte [r10+1], '/'
    je .comment
.not_slash:

    ; decimal integer
    cmp al, '0'
    jb .not_digit
    cmp al, '9'
    ja .not_digit
    jmp .number

.not_digit:
    ; identifier [A-Za-z_][A-Za-z0-9_]*
    mov cl, al
    call is_ident_start
    test rax, rax
    jz .operator
    jmp .ident

.space:
    inc r10
    inc r12
    jmp .loop

.newline:
    inc r10
    inc r11
    mov r12, 1
    jmp .loop

.comment:
    inc r10
    inc r12
    inc r10
    inc r12
.cc_loop:
    mov al, [r10]
    test al, al
    jz .eof
    cmp al, 10
    je .cc_nl
    inc r10
    inc r12
    jmp .cc_loop
.cc_nl:
    inc r10
    inc r11
    mov r12, 1
    jmp .loop

.string:
    mov r9, r10                         ; absolute start pointer (opening quote)
    mov r13, r12                        ; start column
    inc r10
    inc r12
    mov rax, [r15+G_DATA_LEN]
    mov [r15+G_EXTRA_A], rax            ; data offset of the first decoded byte
    mov qword [r15+G_STR_LEN], 0        ; decoded length (without final NUL)
.str_loop:
    mov al, [r10]
    test al, al
    jz .str_bad
    cmp al, '"'
    je .str_end
    cmp al, '\'
    je .str_esc
.str_emit:
    call emit_data_byte
    inc qword [r15+G_STR_LEN]
    inc r10
    inc r12
    jmp .str_loop
.str_esc:
    inc r10
    inc r12
    mov al, [r10]
    test al, al
    jz .str_bad
    cmp al, 'n'
    je .esc_n
    cmp al, 't'
    je .esc_t
    cmp al, '"'
    je .esc_quote
    cmp al, '\'
    je .esc_slash
    cmp al, '0'
    je .esc_zero
    jmp .str_bad
.esc_n:
    mov al, 10
    jmp .str_emit
.esc_t:
    mov al, 9
    jmp .str_emit
.esc_quote:
    mov al, '"'
    jmp .str_emit
.esc_slash:
    mov al, '\'
    jmp .str_emit
.esc_zero:
    xor al, al
    jmp .str_emit
.str_end:
    inc r10                             ; consume closing quote
    inc r12
    xor al, al                          ; NUL terminator, not counted in length
    call emit_data_byte
    mov rax, TK_STR
    mov rcx, [r15+G_EXTRA_A]            ; token value = data offset
    mov rdx, [r15+G_STR_LEN]            ; token length = decoded length
    mov [r15+G_TMP], rdx
    mov rdx, r11                        ; line
    mov r8, r13                         ; column
    call token_tail
    jmp .loop
.str_bad:
    mov [r15+G_LINE], r11
    mov [r15+G_COL], r12
    mov rbx, msg_badchar
    mov r12, msg_badchar.len
    call fatal

.number:
    mov r9, r10                         ; absolute start pointer
    mov r13, r12                        ; start column
    xor r8, r8                          ; numeric value
    cmp byte [r10], '0'
    jne .num_loop
    mov al, [r10+1]
    cmp al, 'x'
    je .hex_pre
    cmp al, 'X'
    je .hex_pre
    cmp al, 'b'
    je .bin_pre
    cmp al, 'B'
    je .bin_pre
    jmp .num_loop
.hex_pre:
    add r10, 2
    add r12, 2
    xor rdx, rdx                        ; digits seen
.hex_loop:
    movzx eax, byte [r10]
    call hex_digit_value
    cmp rax, -1
    je .hex_end
    shl r8, 4
    add r8, rax
    inc r10
    inc r12
    inc rdx
    jmp .hex_loop
.hex_end:
    test rdx, rdx
    jz .num_bad
    mov cl, [r10]
    call is_ident_part
    test rax, rax
    jnz .num_bad
    jmp .num_done
.bin_pre:
    add r10, 2
    add r12, 2
    xor rdx, rdx                        ; digits seen
.bin_loop:
    movzx eax, byte [r10]
    cmp al, '0'
    jb .bin_end
    cmp al, '1'
    ja .bin_end
    sub eax, '0'
    shl r8, 1
    add r8, rax
    inc r10
    inc r12
    inc rdx
    jmp .bin_loop
.bin_end:
    test rdx, rdx
    jz .num_bad
    mov cl, [r10]
    call is_ident_part
    test rax, rax
    jnz .num_bad
    jmp .num_done
.num_loop:
    movzx eax, byte [r10]
    cmp al, '0'
    jb .num_done
    cmp al, '9'
    ja .num_done
    sub eax, '0'
    imul r8, r8, 10
    add r8, rax
    inc r10
    inc r12
    jmp .num_loop
.num_done:
    mov rax, TK_INT
    mov rcx, r8
    call lex_emit_token
    jmp .loop
.num_bad:
    mov [r15+G_LINE], r11
    mov [r15+G_COL], r12
    mov rbx, msg_badnum
    mov r12, msg_badnum.len
    call fatal

.ident:
    mov r9, r10                         ; absolute start pointer
    mov r13, r12                        ; start column
    mov r8, [fnv_basis]                 ; FNV-1a offset basis
.ident_loop:
    movzx eax, byte [r10]
    mov cl, al
    call is_ident_part
    test rax, rax
    jz .ident_done
    movzx rax, cl                       ; hash the ORIGINAL byte, not the bool
    xor r8, rax
    mov rbx, [fnv_prime]
    imul r8, rbx
    inc r10
    inc r12
    jmp .ident_loop
.ident_done:
    mov rax, r8                         ; hash
    mov rbx, [hash_let]
    cmp rax, rbx
    je .kw_let
    mov rbx, [hash_print]
    cmp rax, rbx
    je .kw_print
    mov rbx, [hash_exit]
    cmp rax, rbx
    je .kw_exit
    mov rbx, [hash_fn]
    cmp rax, rbx
    je .kw_fn
    mov rbx, [hash_return]
    cmp rax, rbx
    je .kw_return
    mov rbx, [hash_true]
    cmp rax, rbx
    je .kw_true
    mov rbx, [hash_false]
    cmp rax, rbx
    je .kw_false
    mov rbx, [hash_if]
    cmp rax, rbx
    je .kw_if
    mov rbx, [hash_else]
    cmp rax, rbx
    je .kw_else
    mov rbx, [hash_while]
    cmp rax, rbx
    je .kw_while
    mov rbx, [hash_for]
    cmp rax, rbx
    je .kw_for
    mov rbx, [hash_struct]
    cmp rax, rbx
    je .kw_struct
    mov rbx, [hash_len]
    cmp rax, rbx
    je .kw_len
    mov rbx, [hash_const]
    cmp rax, rbx
    je .kw_const
    mov rbx, [hash_null]
    cmp rax, rbx
    je .kw_null
    mov rbx, [hash_match]
    cmp rax, rbx
    je .kw_match
    mov rax, TK_IDENT
    mov rcx, r8
    call lex_emit_token
    jmp .loop
.kw_let:
    mov rax, TK_LET
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_print:
    mov rax, TK_PRINT
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_exit:
    mov rax, TK_EXIT
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_fn:
    mov rax, TK_FN
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_return:
    mov rax, TK_RETURN
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_true:
    mov rax, TK_TRUE
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_false:
    mov rax, TK_FALSE
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_if:
    mov rax, TK_IF
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_else:
    mov rax, TK_ELSE
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_while:
    mov rax, TK_WHILE
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_for:
    mov rax, TK_FOR
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_struct:
    mov rax, TK_STRUCT
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_len:
    mov rax, TK_LENKW
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_const:
    mov rax, TK_CONST
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_null:
    mov rax, TK_NULL
    xor rcx, rcx
    call lex_emit_token
    jmp .loop
.kw_match:
    mov rax, TK_MATCH
    xor rcx, rcx
    call lex_emit_token
    jmp .loop

.operator:
    mov al, [r10]                       ; is_ident_start may have zeroed al
    mov r9, r10
    mov r13, r12
    xor rcx, rcx
    cmp al, '+'
    je .op_plus
    cmp al, '-'
    je .minus_check
    cmp al, '*'
    je .op_star
    cmp al, '/'
    je .op_slash
    cmp al, '%'
    je .op_pct
    cmp al, '('
    je .op_lparen
    cmp al, ')'
    je .op_rparen
    cmp al, '{'
    je .op_lbrace
    cmp al, '}'
    je .op_rbrace
    cmp al, ';'
    je .op_semi
    cmp al, ','
    je .op_comma
    cmp al, '['
    je .op_lbracket
    cmp al, ']'
    je .op_rbracket
    cmp al, '.'
    je .op_dot
    cmp al, ':'
    je .op_colon
    cmp al, '='
    je .eq_check
    cmp al, '!'
    je .bang_check
    cmp al, '<'
    je .lt_check
    cmp al, '>'
    je .gt_check
    cmp al, '&'
    je .amp_check
    cmp al, '|'
    je .pipe_check
    cmp al, '^'
    je .caret_check
    cmp al, '~'
    je .tilde_check
    mov [r15+G_LINE], r11
    mov [r15+G_COL], r12
    mov rbx, msg_badchar
    mov r12, msg_badchar.len
    call fatal

.minus_check:
    cmp byte [r10+1], '>'
    je .op_arrow
    mov rax, TK_MINUS
    jmp .op_emit1
.eq_check:
    cmp byte [r10+1], '>'
    je .op_fatarrow
    cmp byte [r10+1], '='
    je .op_eqeq
    mov rax, TK_EQ
    jmp .op_emit1
.op_fatarrow:
    mov rax, TK_FATARROW
    jmp .op_emit2
.bang_check:
    cmp byte [r10+1], '='
    je .op_ne
    mov rax, TK_BANG
    jmp .op_emit1
.lt_check:
    cmp byte [r10+1], '='
    je .op_le
    cmp byte [r10+1], '<'
    je .op_shl
    mov rax, TK_LT
    jmp .op_emit1
.gt_check:
    cmp byte [r10+1], '='
    je .op_ge
    cmp byte [r10+1], '>'
    je .op_shr
    mov rax, TK_GT
    jmp .op_emit1
.amp_check:
    cmp byte [r10+1], '&'
    je .amp_amp
    mov rax, TK_AMP
    jmp .op_emit1
.amp_amp:
    mov rax, TK_ANDAND
    jmp .op_emit2
.pipe_check:
    cmp byte [r10+1], '|'
    je .pipe_pipe
    mov rax, TK_PIPE
    jmp .op_emit1
.pipe_pipe:
    mov rax, TK_OROR
    jmp .op_emit2
.caret_check:
    mov rax, TK_CARET
    jmp .op_emit1
.tilde_check:
    mov rax, TK_TILDE
    jmp .op_emit1
.op_shl:
    mov rax, TK_SHL
    jmp .op_emit2
.op_shr:
    mov rax, TK_SHR
    jmp .op_emit2
.badchar:
    mov [r15+G_LINE], r11
    mov [r15+G_COL], r12
    mov rbx, msg_badchar
    mov r12, msg_badchar.len
    call fatal

.op_plus:
    mov rax, TK_PLUS
    jmp .op_emit1
.op_star:
    mov rax, TK_STAR
    jmp .op_emit1
.op_slash:
    mov rax, TK_SLASH
    jmp .op_emit1
.op_pct:
    mov rax, TK_PCT
    jmp .op_emit1
.op_lparen:
    mov rax, TK_LPAREN
    jmp .op_emit1
.op_rparen:
    mov rax, TK_RPAREN
    jmp .op_emit1
.op_lbrace:
    mov rax, TK_LBRACE
    jmp .op_emit1
.op_rbrace:
    mov rax, TK_RBRACE
    jmp .op_emit1
.op_semi:
    mov rax, TK_SEMI
    jmp .op_emit1
.op_comma:
    mov rax, TK_COMMA
    jmp .op_emit1
.op_lbracket:
    mov rax, TK_LBRACKET
    jmp .op_emit1
.op_rbracket:
    mov rax, TK_RBRACKET
    jmp .op_emit1
.op_dot:
    mov rax, TK_DOT
    jmp .op_emit1
.op_colon:
    mov rax, TK_COLON
    jmp .op_emit1
.op_eqeq:
    mov rax, TK_EQEQ
    jmp .op_emit2
.op_ne:
    mov rax, TK_NE
    jmp .op_emit2
.op_le:
    mov rax, TK_LE
    jmp .op_emit2
.op_ge:
    mov rax, TK_GE
    jmp .op_emit2
.op_andand:
    mov rax, TK_ANDAND
    jmp .op_emit2
.op_oror:
    mov rax, TK_OROR
    jmp .op_emit2
.op_arrow:
    mov rax, TK_ARROW
    jmp .op_emit2
.op_lt:
    mov rax, TK_LT
    jmp .op_emit1
.op_gt:
    mov rax, TK_GT
    jmp .op_emit1
.op_bang:
    mov rax, TK_BANG
    jmp .op_emit1
.op_emit1:
    inc r10
    inc r12
    call lex_emit_token
    jmp .loop
.op_emit2:
    inc r10
    inc r12
    inc r10
    inc r12
    call lex_emit_token
    jmp .loop

.eof:
    mov rax, TK_EOF
    xor rcx, rcx
    call lex_emit_token
    ret

; ---------------------------------------------------------------------------
; lex_emit_token -- rax=kind, rcx=value, r9=start pointer, r10=cursor,
;                   r11=line, r13=start column. Computes offset+length.
; ---------------------------------------------------------------------------
lex_emit_token:
    mov rdx, r11                        ; line
    mov r8, r13                         ; column
    mov rbx, r10
    sub rbx, r9                         ; token length
    mov [r15+G_TMP], rbx                ; keep r10 (source cursor) intact
    ; fall through to token_tail

; token_tail: rax=kind, rcx=value, rdx=line, r8=col,
;             r9=absolute start pointer, G_TMP=length
token_tail:
    lea rbx, [r15+ARENA_SOURCE]
    sub r9, rbx                         ; relative byte offset
    mov r14, [r15+G_TOK_COUNT]
    shl r14, 5
    lea r14, [r15+ARENA_TOKENS+r14]
    mov [r14+TK_KIND], rax
    mov [r14+TK_VAL], rcx
    mov [r14+TK_LINE], edx
    mov [r14+TK_COL], r8d
    mov [r14+TK_OFF], r9d
    cmp qword [r14+TK_KIND], TK_STR
    jne .token_generic_len
    mov eax, [r15+G_STR_LEN]            ; decoded string length
    jmp .token_store_len
.token_generic_len:
    mov eax, [r15+G_TMP]
.token_store_len:
    mov [r14+TK_LEN], eax
    inc qword [r15+G_TOK_COUNT]
    ret

; ---------------------------------------------------------------------------
is_ident_start:  ; al -> rax bool
    cmp al, 128                         ; UTF-8 continuation/lead bytes are identifier chars
    jae .yes
    cmp al, 'a'
    jb .upper
    cmp al, 'z'
    ja .underscore
    mov rax, 1
    ret
.upper:
    cmp al, 'A'
    jb .underscore
    cmp al, 'Z'
    ja .underscore
    mov rax, 1
    ret
.underscore:
    cmp al, '_'
    je .yes
    xor rax, rax
    ret
.yes:
    mov rax, 1
    ret

is_ident_part:   ; cl holds the character (al is clobbered by the nested call)
    push rcx
    mov al, cl
    call is_ident_start
    pop rcx
    test rax, rax
    jnz .yes
    mov al, cl
    cmp al, '0'
    jb .no
    cmp al, '9'
    ja .no
.yes:
    mov rax, 1
    ret
.no:
    xor rax, rax
    ret

; ===========================================================================
; PARSER + CODE EMITTER
; ===========================================================================
cur_tok:
    mov rax, [r15+G_TOK_POS]
    shl rax, 5
    lea rax, [r15+ARENA_TOKENS+rax]
    ret

next_tok:
    inc qword [r15+G_TOK_POS]
    call cur_tok
    mov r13, rax
    mov [r15+G_ERR_TOK], r13           ; diagnostics always know the current token
    ret

emit_byte:
    mov rdi, [r15+G_CODE_LEN]
    mov [r15+ARENA_CODE+rdi], al
    inc qword [r15+G_CODE_LEN]
    ret

emit_dword:
    mov rdi, [r15+G_CODE_LEN]
    lea rdx, [r15+ARENA_CODE+rdi]
    mov [rdx], eax
    add qword [r15+G_CODE_LEN], 4
    ret

emit_qword:                             ; rax = 8-byte immediate
    mov rdi, [r15+G_CODE_LEN]
    lea rdx, [r15+ARENA_CODE+rdi]
    mov [rdx], rax
    add qword [r15+G_CODE_LEN], 8
    ret

emit_moffs_load_rax:                    ; rax=data offset -> mov rax,[vaddr+offset]
    add rax, [r15+G_DATA_VADDR]
    mov rcx, rax
    EB 0x48
    EB 0xA1
    mov eax, ecx
    call emit_qword
    ret

emit_moffs_store_rax:                   ; rax=data offset -> mov [vaddr+offset],rax
    add rax, [r15+G_DATA_VADDR]
    mov rcx, rax
    EB 0x48
    EB 0xA3
    mov eax, ecx
    call emit_qword
    ret

emit_moffs_load_rcx:                    ; rax=data offset -> mov rcx,[vaddr+offset]
    add rax, [r15+G_DATA_VADDR]
    mov rcx, rax
    EB 0x48
    EB 0x8B
    EB 0x0C
    EB 0x25
    mov eax, ecx
    call emit_dword
    ret

emit_call_iat:                          ; rax=data offset -> call qword [vaddr+offset]
    add rax, [r15+G_DATA_VADDR]
    mov rcx, rax
    EB 0xFF
    EB 0x14
    EB 0x25
    mov eax, ecx
    call emit_dword
    ret

emit_syscall:                           ; eax=syscall number -> mov eax,imm32 + syscall
    mov ecx, eax
    EB 0xB8
    mov eax, ecx
    call emit_dword
    EB 0x0F
    EB 0x05
    ret

emit_syscall_generic:                   ; syscall(num,a1..a5) already in registers
    EB 0x89
    EB 0xF8                             ; mov eax,edi
    EB 0x48
    EB 0x89
    EB 0xF7                             ; mov rdi,rsi
    EB 0x48
    EB 0x89
    EB 0xD6                             ; mov rsi,rdx
    EB 0x48
    EB 0x89
    EB 0xCA                             ; mov rdx,rcx
    EB 0x4D
    EB 0x89
    EB 0xC2                             ; mov r10,r8
    EB 0x4D
    EB 0x89
    EB 0xC8                             ; mov r8,r9
    EB 0x45
    EB 0x31
    EB 0xC9                             ; xor r9d,r9d
    EB 0x0F
    EB 0x05                             ; syscall
    ret

emit_heap_load:                         ; mov rax,[heap pointer slot]
    mov rax, [r15+G_HEAP_OFFSET]
    call emit_moffs_load_rax
    ret

emit_heap_store:                        ; mov [heap pointer slot],rax
    mov rax, [r15+G_HEAP_OFFSET]
    call emit_moffs_store_rax
    ret

; ---- small x86-64 instruction helpers used by M3 ---------------------------
emit_load_disp8:                         ; rax=disp -> mov rax,[rbp+disp8]
    mov cl, al                          ; keep the disp8 before EB clobbers al
    EB 0x48
    EB 0x8B
    EB 0x45
    mov al, cl
    call emit_byte
    ret

emit_load_disp32:                        ; rax=disp -> mov rax,[rbp+disp32]
    mov rcx, rax                        ; EB clobbers al, so save the disp32
    EB 0x48
    EB 0x8B
    EB 0x85
    mov eax, ecx
    call emit_dword
    ret

emit_lea_disp32:                         ; rax=disp -> lea rax,[rbp+disp32]
    mov rcx, rax
    EB 0x48
    EB 0x8D
    EB 0x85
    mov eax, ecx
    call emit_dword
    ret

emit_store_eax_disp32:                   ; rax=disp -> mov [rbp+disp32],rax
    mov rcx, rax
    EB 0x48
    EB 0x89
    EB 0x85
    mov eax, ecx
    call emit_dword
    ret

emit_load_qword_disp32:                  ; rax=disp -> mov rax,[rbp+disp32]
    mov rcx, rax
    EB 0x48
    EB 0x8B
    EB 0x85
    mov eax, ecx
    call emit_dword
    ret

emit_store_rax_disp32:                   ; rax=disp -> mov [rbp+disp32],rax
    mov rcx, rax
    EB 0x48
    EB 0x89
    EB 0x85
    mov eax, ecx
    call emit_dword
    ret

emit_sub_eax_disp32:                     ; rax=disp -> sub eax,[rbp+disp32]
    mov rcx, rax
    EB 0x2B
    EB 0x85
    mov eax, ecx
    call emit_dword
    ret

emit_mov_eax_imm:                        ; eax=value -> mov eax,imm32
    mov ecx, eax                        ; EB clobbers al, so save the value
    EB 0xB8
    mov eax, ecx
    call emit_dword
    ret

emit_shl_eax_3:                          ; shl eax,3
    EB 0xC1
    EB 0xE0
    EB 0x03
    ret

emit_mov_rdx_rax:                        ; mov rdx,rax
    EB 0x48
    EB 0x89
    EB 0xC2
    ret

emit_add_rax_rdx:                        ; add rax,rdx
    EB 0x48
    EB 0x01
    EB 0xD0
    ret

emit_pop_rcx:                            ; pop rcx
    EB 0x59
    ret

emit_shl_rcx_3:                          ; shl rcx,3
    EB 0x48
    EB 0xC1
    EB 0xE1
    EB 0x03
    ret

emit_add_rax_rcx:                        ; add rax,rcx
    EB 0x48
    EB 0x01
    EB 0xC8
    ret

emit_load_eax_ptr:                       ; mov eax,[rax]
    EB 0x8B
    EB 0x00
    ret

emit_loadzx_eax_ptr:                     ; movzx eax,byte [rax]
    EB 0x0F
    EB 0xB6
    EB 0x00
    ret

emit_store_edx_ptr:                      ; mov [rax],edx
    EB 0x89
    EB 0x10
    ret

set_int_type:
    mov qword [r15+G_EXPR_TYPE], TY_INT
    mov qword [r15+G_EXPR_AUX], 0
    ret

; ---- static data image for the generated program ---------------------------
emit_data_byte:                          ; al -> one byte at ARENA_DATA
    mov rdx, [r15+G_DATA_LEN]
    mov [r15+ARENA_DATA+rdx], al
    inc qword [r15+G_DATA_LEN]
    ret

emit_data_dword:                         ; eax -> four bytes
    mov rdx, [r15+G_DATA_LEN]
    lea rcx, [r15+ARENA_DATA+rdx]
    mov [rcx], eax
    add qword [r15+G_DATA_LEN], 4
    ret

emit_data_qword:                         ; rax -> eight bytes
    mov rdx, [r15+G_DATA_LEN]
    lea rcx, [r15+ARENA_DATA+rdx]
    mov [rcx], rax
    add qword [r15+G_DATA_LEN], 8
    ret

align_data_16:
    mov rax, [r15+G_DATA_LEN]
    and rax, 15
    jz .done
    mov rcx, 16
    sub rcx, rax
.loop:
    xor eax, eax
    call emit_data_byte
    dec rcx
    jnz .loop
.done:
    ret

emit_data_addr:                          ; rax = data offset -> emit mov eax,addr32
    add rax, [r15+G_DATA_VADDR]
    mov rcx, rax
    EB 0xB8
    mov eax, ecx
    call emit_dword
    ret

add_patch:                              ; rax=label index, rcx=direct target
    mov rdx, [r15+G_PATCH_CNT]
    mov [r15+G_LAST_PATCH], rdx          ; remember index for later fixups
    imul rdx, rdx, 24
    lea rdi, [r15+ARENA_PATCHES+rdx]
    mov rdx, [r15+G_CODE_LEN]
    sub rdx, 4
    mov [rdi+P_IMM], rdx
    mov [rdi+P_TARGET], rcx
    mov [rdi+P_LABEL], rax
    inc qword [r15+G_PATCH_CNT]
    ret

set_patch_target:                       ; rax=patch index, rcx=target offset
    imul rax, rax, 24
    lea rdx, [r15+ARENA_PATCHES+rax]
    mov [rdx+P_TARGET], rcx
    mov qword [rdx+P_LABEL], 0
    ret

set_label:                              ; rax = label index
    lea rdx, [r15+G_LABELS]
    shl rax, 3
    mov rcx, [r15+G_CODE_LEN]
    mov [rdx+rax], rcx
    ret

resolve_patches:
    mov rcx, [r15+G_PATCH_CNT]
    xor rsi, rsi
.loop:
    cmp rsi, rcx
    jge .done
    lea rdi, [r15+ARENA_PATCHES]
    imul rax, rsi, 24
    add rdi, rax
    mov rax, [rdi+P_LABEL]
    test rax, rax
    jz .direct
    lea rdx, [r15+G_LABELS]
    mov rdx, [rdx+rax*8]
    jmp .have
.direct:
    mov rdx, [rdi+P_TARGET]
.have:
    mov rax, [rdi+P_IMM]
    sub rdx, rax
    sub rdx, 4
    lea r8, [r15+ARENA_CODE+rax]
    mov [r8], edx
    inc rsi
    jmp .loop
.done:
    ret

; ===========================================================================
; FUNCTION TABLE -- first pass over tokens, then code emission
; ===========================================================================
tok_at:                                 ; rax = token index -> rax = token ptr
    shl rax, 5
    lea rax, [r15+ARENA_TOKENS+rax]
    ret

register_functions:
    xor rcx, rcx                        ; token index
.reg_loop:
    mov rax, rcx
    call tok_at
    mov rdx, [rax+TK_KIND]
    cmp rdx, TK_EOF
    je .done
    cmp rdx, TK_FN
    jne .next
    mov rax, rcx
    inc rax
    call tok_at
    cmp qword [rax+TK_KIND], TK_IDENT
    jne .bad
    mov r8, [rax+TK_VAL]                ; function name hash
    mov r9, rcx
    add r9, 2                           ; token after the name
.find_body:
    mov rax, r9
    call tok_at
    mov rdx, [rax+TK_KIND]
    cmp rdx, TK_LBRACE
    je .found
    cmp rdx, TK_EOF
    je .bad
    inc r9
    jmp .find_body
.found:
    mov r10, [r15+G_FUNC_COUNT]
    cmp r10, 112                        ; labels 16..127 are free for functions
    jge .too_many_fn
    lea r11, [r15+ARENA_FUNCS]
    mov r12, r10
    shl r12, 5
    add r11, r12
    mov [r11], r8                       ; hash
    mov rax, r10
    add rax, 16
    mov [r11+8], rax                    ; label index
    mov [r11+16], r9                    ; token index of '{'
    mov r12, rcx
    add r12, 2
    mov [r11+24], r12                   ; first parameter token
    inc qword [r15+G_FUNC_COUNT]
.next:
    inc rcx
    jmp .reg_loop
.done:
    ret
.bad:
    mov rbx, msg_badfn
    mov r12, msg_badfn.len
    call fatal
.too_many_fn:
    mov rbx, msg_too_many_fn
    mov r12, msg_too_many_fn.len
    call fatal

; ---- struct table: first pass over `struct Name { field: type, ... }` ------
register_structs:
    xor rcx, rcx                        ; token index
.rs_loop:
    mov rax, rcx
    call tok_at
    mov rdx, [rax+TK_KIND]
    cmp rdx, TK_EOF
    je .done
    cmp rdx, TK_STRUCT
    jne .next
    mov rax, rcx
    inc rax
    call tok_at
    cmp qword [rax+TK_KIND], TK_IDENT
    jne .bad
    mov r8, [rax+TK_VAL]                ; struct name hash
    mov r9, rcx
    add r9, 2
.rs_find_brace:
    mov rax, r9
    call tok_at
    mov rdx, [rax+TK_KIND]
    cmp rdx, TK_LBRACE
    je .found_brace
    cmp rdx, TK_EOF
    je .bad
    inc r9
    jmp .rs_find_brace
.found_brace:
    mov r11, [r15+G_STRUCT_COUNT]
    cmp r11, 32
    jge .bad
    lea r10, [r15+ARENA_STRUCTS]
    imul rax, r11, ST_SIZE
    add r10, rax                        ; r10 = this struct record
    mov [r10+ST_HASH], r8
    mov qword [r10+ST_COUNT], 0
    mov r12, r9                         ; token cursor inside the braces
.rs_field_loop:
    inc r12
    mov rax, r12
    call tok_at
    mov rdx, [rax+TK_KIND]
    cmp rdx, TK_RBRACE
    je .fields_done
    cmp rdx, TK_EOF
    je .bad
    cmp rdx, TK_IDENT
    jne .rs_field_loop
    mov rax, r12
    inc rax
    call tok_at
    cmp qword [rax+TK_KIND], TK_COLON
    jne .rs_field_loop
    mov r8, [r15+G_STRUCT_COUNT]
    imul r8, r8, ST_SIZE
    lea rdx, [r15+ARENA_STRUCTS+r8]
    mov r8, [r10+ST_COUNT]
    cmp r8, 6
    jge .bad
    shl r8, 4
    lea r8, [rdx+ST_FIELDS+r8]
    mov rax, r12
    call tok_at
    mov rax, [rax+TK_VAL]
    mov [r8], rax                       ; field name hash
    mov rax, [r10+ST_COUNT]
    shl rax, 3
    mov [r8+8], rax                     ; 8-byte slot offset
    inc qword [r10+ST_COUNT]
    jmp .rs_field_loop
.next:
    inc rcx
    jmp .rs_loop
.fields_done:
    inc qword [r15+G_STRUCT_COUNT]
    mov rcx, r12
    jmp .rs_loop
.done:
    ret
.bad:
    mov rbx, msg_badstruct
    mov r12, msg_badstruct.len
    call fatal

find_struct:                            ; rax=hash -> rax=index or -1
    xor rcx, rcx
.loop:
    cmp rcx, [r15+G_STRUCT_COUNT]
    jge .no
    lea rdx, [r15+ARENA_STRUCTS]
    imul r8, rcx, ST_SIZE
    add rdx, r8
    cmp [rdx+ST_HASH], rax
    je .yes
    inc rcx
    jmp .loop
.yes:
    mov rax, rcx
    ret
.no:
    mov rax, -1
    ret

find_field:                             ; rax=struct index, rbx=field hash -> offset
    lea rdx, [r15+ARENA_STRUCTS]
    imul r8, rax, ST_SIZE
    add rdx, r8
    mov rcx, [rdx+ST_COUNT]
    xor r9, r9
.loop:
    cmp r9, rcx
    jge .no
    mov r10, r9
    shl r10, 4
    lea r10, [rdx+ST_FIELDS+r10]
    cmp [r10], rbx
    je .yes
    inc r9
    jmp .loop
.yes:
    mov rax, [r10+8]
    ret
.no:
    mov rax, -1
    ret

find_func:                              ; rax=hash -> rax=label or -1
    xor rcx, rcx
.loop:
    cmp rcx, [r15+G_FUNC_COUNT]
    jge .no
    lea rdx, [r15+ARENA_FUNCS]
    mov r8, rcx
    shl r8, 5
    add rdx, r8
    cmp [rdx], rax
    je .yes
    inc rcx
    jmp .loop
.yes:
    mov rax, [rdx+8]
    ret
.no:
    mov rax, -1
    ret

emit_functions:
    xor rsi, rsi
.loop:
    mov rcx, [r15+G_FUNC_COUNT]         ; rcx is clobbered by parse_expr; reload
    cmp rsi, rcx
    jge .done
    lea rbp, [r15+ARENA_FUNCS]          ; rbp = current function record
    imul rax, rsi, 32
    add rbp, rax
    mov rax, [rbp+8]
    call set_label
    mov qword [r15+G_SYM_COUNT], 0
    mov qword [r15+G_SLOT_COUNT], 0
    mov qword [r15+G_IN_FUNC], 1
    ; prologue: push rbp / mov rbp,rsp / sub rsp,0x200 (64 locals)
    EB 0x55
    EB 0x48
    EB 0x89
    EB 0xE5
    EB 0x48
    EB 0x81
    EB 0xEC
    E4 0x200
    ; spill the six possible argument registers into local slots
    mov r8, [rbp+24]                    ; first parameter token index
    mov [r15+G_PARAM_IDX], r8
    mov qword [r15+G_PARAM_CNT], 0
.param_loop:
    mov rax, [r15+G_PARAM_IDX]
    call tok_at
    mov rdx, [rax+TK_KIND]
    cmp rdx, TK_RPAREN
    je .params_done
    cmp rdx, TK_IDENT
    jne .skip
    cmp qword [rax+32+TK_KIND], TK_COLON ; real parameter is followed by ':'
    jne .skip
    mov rbx, [rax+TK_VAL]               ; parameter name hash
    mov rax, [r15+G_PARAM_CNT]
    mov r9, rax                         ; emit_arg_store expects r9 = arg index
    call emit_arg_store
    mov rax, rbx
    mov rcx, TY_INT
    xor rdx, rdx
    call add_sym
    inc qword [r15+G_PARAM_CNT]
.skip:
    inc qword [r15+G_PARAM_IDX]
    jmp .param_loop
.params_done:
    mov rax, [rbp+16]
    inc rax
    mov [r15+G_TOK_POS], rax
    call cur_tok
    mov r13, rax
    mov [r15+G_ERR_TOK], r13
    call parse_block_body
    ; implicit return 0 if no explicit return was hit
    EB 0x31
    EB 0xC0
    EB 0xC9
    EB 0xC3
    inc rsi
    jmp .loop
.done:
    mov qword [r15+G_IN_FUNC], 0
    ret

emit_arg_store:                         ; r9 = argument index 0..5
    mov r10, r9
    inc r10
    neg r10
    shl r10, 3                          ; disp8 = -8*(index+1)
    cmp r9, 0
    je .a0
    cmp r9, 1
    je .a1
    cmp r9, 2
    je .a2
    cmp r9, 3
    je .a3
    cmp r9, 4
    je .a4
    jmp .a5
.a0:
    EB 0x48
    EB 0x89
    EB 0x7D
    jmp .disp
.a1:
    EB 0x48
    EB 0x89
    EB 0x75
    jmp .disp
.a2:
    EB 0x48
    EB 0x89
    EB 0x55
    jmp .disp
.a3:
    EB 0x48
    EB 0x89
    EB 0x4D
    jmp .disp
.a4:
    EB 0x4C
    EB 0x89
    EB 0x45
    jmp .disp
.a5:
    EB 0x4C
    EB 0x89
    EB 0x4D
.disp:
    mov al, r10b
    call emit_byte
    ret

;; --------------------------------------------------------------------------
expect:                                 ; rax = expected kind
    cmp [r13+TK_KIND], rax
    je .ok
    mov rbx, msg_expected
    mov r12, msg_expected.len
    call fatal
.ok:
    call next_tok
    ret

parse_program:
.loop:
    mov rax, [r13+TK_KIND]
    cmp rax, TK_EOF
    je .done
    call parse_statement
    jmp .loop
.done:
    ret

parse_block_body:                       ; current token = first token after '{'
.loop:
    mov rax, [r13+TK_KIND]
    cmp rax, TK_RBRACE
    je .done
    cmp rax, TK_EOF
    je .bad
    call parse_statement
    jmp .loop
.done:
    cmp qword [r13+TK_KIND], TK_RBRACE
    jne .bad
    call next_tok                       ; consume '}'
    ret
.bad:
    mov rbx, msg_rbrace
    mov r12, msg_rbrace.len
    call fatal

parse_statement:
    mov rax, [r13+TK_KIND]
    cmp rax, TK_LET
    je .let
    cmp rax, TK_CONST
    je .const
    cmp rax, TK_PRINT
    je .print
    cmp rax, TK_EXIT
    je .exit
    cmp rax, TK_RETURN
    je .return
    cmp rax, TK_IF
    je .if
    cmp rax, TK_MATCH
    je .match
    cmp rax, TK_WHILE
    je .while
    cmp rax, TK_FOR
    je .for
    cmp rax, TK_FN
    je .fn_decl
    cmp rax, TK_STRUCT
    je .fn_decl                         ; struct bodies are skipped the same way
    cmp rax, TK_LBRACE
    je .block
    cmp rax, TK_SEMI
    je .empty
    cmp rax, TK_STAR
    je .assign                          ; *p = expr
    cmp rax, TK_IDENT
    jne .bad
    cmp qword [r13+32+TK_KIND], TK_EQ   ; lookahead: name '='
    je .assign
    cmp qword [r13+32+TK_KIND], TK_LBRACKET
    je .assign
    cmp qword [r13+32+TK_KIND], TK_DOT
    je .assign
    jmp .expr_stmt                      ; bare call, e.g. close(fd)
.expr_stmt:
    call parse_expr                     ; value lands in generated eax; stack already balanced
    jmp .tail
.let:
    call parse_let
    jmp .tail
.const:
    call parse_const
    jmp .tail
.print:
    call parse_print
    jmp .tail
.exit:
    call parse_exit
    jmp .tail
.return:
    call parse_return
    jmp .tail
.if:
    call parse_if
    jmp .tail
.match:
    call parse_match
    jmp .tail
.while:
    call parse_while
    jmp .tail
.for:
    call parse_for
    jmp .tail
.block:
    call next_tok                       ; consume '{'
    call parse_block_body
    jmp .tail
.empty:
    call next_tok
    ret
.fn_decl:
    call skip_fn_decl
    jmp .tail
.assign:
    call parse_assign
    jmp .tail
.bad:
    mov rbx, msg_statement
    mov r12, msg_statement.len
    call fatal
.tail:
    cmp qword [r13+TK_KIND], TK_SEMI    ; ';' is optional everywhere except for(;;)
    jne .done
    call next_tok
.done:
    ret

skip_fn_decl:                           ; skip a whole fn definition token range
    xor r8, r8                          ; brace depth
.scan:
    mov rax, [r13+TK_KIND]
    cmp rax, TK_EOF
    je .done
    cmp rax, TK_LBRACE
    jne .not_open
    inc r8
    jmp .next
.not_open:
    cmp rax, TK_RBRACE
    jne .next
    dec r8
    test r8, r8
    jz .done
.next:
    call next_tok
    jmp .scan
.done:
    cmp r8, 0
    je .consume
    mov rbx, msg_rbrace
    mov r12, msg_rbrace.len
    call fatal
.consume:
    call next_tok                       ; consume final '}'
    ret

parse_assign:
    cmp qword [r13+TK_KIND], TK_STAR
    je .ptr_store
    cmp qword [r13+32+TK_KIND], TK_LBRACKET
    je .index_store
    cmp qword [r13+32+TK_KIND], TK_DOT
    je .field_store

    ; plain scalar / string / pointer variable assignment
    mov rbx, [r13+TK_VAL]
    call next_tok
    mov rax, TK_EQ
    call expect
    mov r12d, 1
    call parse_expr
    mov rax, rbx
    call lookup_entry
    cmp rax, -1
    je .unknown
    mov r8, rax                         ; keep the symbol record
    ; Refresh the symbol's type/length from the expression just parsed.
    ; Without this, reassigning a shorter string kept the old length and
    ; reassigning a longer one printed only the old number of bytes.
    mov rax, [r15+G_EXPR_TYPE]
    mov [r8+16], rax
    mov rax, [r15+G_EXPR_AUX]
    mov [r8+24], rax
    mov rax, [r8+8]
    call emit_store_eax_disp32
    ret

.ptr_store:
    call next_tok                       ; consume '*'
    cmp qword [r13+TK_KIND], TK_IDENT
    jne .unknown
    mov rax, [r13+TK_VAL]
    call lookup_entry
    cmp rax, -1
    je .unknown
    mov r8, rax
    call next_tok                       ; consume pointer name
    mov rax, TK_EQ
    call expect
    mov r12d, 1
    call parse_expr                     ; eax = value
    EB 0x89                             ; mov edx,eax
    EB 0xC2
    mov rax, [r8+8]                     ; slot holding the address
    call emit_load_qword_disp32
    call emit_store_edx_ptr
    ret

.index_store:
    mov rax, [r13+TK_VAL]
    call lookup_entry
    cmp rax, -1
    je .unknown
    mov r8, rax
    mov rax, [r8+8]
    mov [r15+G_EXTRA_A], rax
    push rax                            ; displacement
    mov rax, [r8+16]
    mov [r15+G_EXTRA_B], rax
    push rax                            ; type
    mov rax, [r8+24]
    push rax                            ; aux (array length)
    call next_tok
    mov rax, TK_LBRACKET
    call expect
    mov r12d, 1
    call parse_expr                     ; eax = index
    pop r10                             ; aux
    pop r11                             ; type
    pop r9                              ; displacement
    cmp r11, TY_ARRAY
    je .istore_guard_array
    cmp r11, TY_SLICE
    je .istore_guard_slice
    jmp .unknown
.istore_guard_array:
    call emit_bounds_guard_imm          ; r10 already holds the array length
    jmp .istore_push
.istore_guard_slice:
    mov rax, r9
    add rax, 8
    mov r10, rax
    call emit_bounds_guard_mem
.istore_push:
    EB 0x50                             ; push rax (index)
    mov rax, TK_RBRACKET
    call expect
    mov rax, TK_EQ
    call expect
    mov r12d, 1
    call parse_expr                     ; eax = value
    EB 0x89                             ; mov edx,eax
    EB 0xC2
    call emit_pop_rcx
    mov rbx, [r15+G_EXTRA_B]
    cmp rbx, TY_ARRAY
    je .istore_array
    cmp rbx, TY_SLICE
    je .istore_slice
    jmp .unknown
.istore_array:
    mov rax, [r15+G_EXTRA_A]
    call emit_lea_disp32
    jmp .istore_tail
.istore_slice:
    mov rax, [r15+G_EXTRA_A]
    call emit_load_qword_disp32
.istore_tail:
    call emit_shl_rcx_3
    call emit_add_rax_rcx
    call emit_store_edx_ptr
    ret

.field_store:
    mov rax, [r13+TK_VAL]
    call lookup_entry
    cmp rax, -1
    je .unknown
    mov r8, rax
    cmp qword [r8+16], TY_STRUCT
    jne .unknown
    mov rax, [r8+24]
    mov [r15+G_EXTRA_A], rax            ; struct index
    mov rax, [r8+8]
    mov [r15+G_EXTRA_B], rax            ; struct base displacement
    call next_tok
    mov rax, TK_DOT
    call expect
    cmp qword [r13+TK_KIND], TK_IDENT
    jne .unknown
    mov rax, [r13+TK_VAL]
    mov [r15+G_FIELD_HASH], rax         ; field hash survives parse_expr
    mov rax, [r15+G_EXTRA_A]
    mov [r15+G_FIELD_STRUCT], rax       ; struct index survives parse_expr
    call next_tok
    mov rax, TK_EQ
    call expect
    mov r12d, 1
    call parse_expr
    mov rax, [r15+G_FIELD_STRUCT]
    mov rbx, [r15+G_FIELD_HASH]
    call find_field
    cmp rax, -1
    je .unknown
    add rax, [r15+G_EXTRA_B]
    call emit_store_eax_disp32
    ret

.unknown:
    mov rbx, msg_unknown_var
    mov r12, msg_unknown_var.len
    call fatal

parse_return:
    cmp qword [r15+G_IN_FUNC], 0
    jne .ok
    mov rbx, msg_return
    mov r12, msg_return.len
    call fatal
.ok:
    call next_tok
    mov r12d, 1
    call parse_expr
    EB 0xC9                             ; leave
    EB 0xC3                             ; ret
    ret

parse_if:
    call next_tok                       ; consume 'if'
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr
    mov rax, TK_RPAREN
    call expect
    EB 0x85                             ; test eax,eax
    EB 0xC0
    EB 0x0F                             ; jz else_label
    EB 0x84
    E4 0
    xor eax, eax
    xor ecx, ecx
    call add_patch
    mov rax, [r15+G_LAST_PATCH]
    push rax                            ; else patch (stack-local, nesting-safe)
    mov rax, TK_LBRACE
    call expect
    call parse_block_body
    EB 0xE9                             ; jmp end_label
    E4 0
    xor eax, eax
    xor ecx, ecx
    call add_patch
    mov rax, [r15+G_LAST_PATCH]
    push rax                            ; end patch
    pop rdx                             ; rdx = end patch
    pop rax                             ; rax = else patch
    push rdx                            ; keep end patch across set_patch_target
    mov rcx, [r15+G_CODE_LEN]
    call set_patch_target
    cmp qword [r13+TK_KIND], TK_ELSE
    jne .finish
    call next_tok
    cmp qword [r13+TK_KIND], TK_IF
    je .else_if
    mov rax, TK_LBRACE
    call expect
    call parse_block_body
    jmp .finish
.else_if:
    call parse_if
.finish:
    pop rax                             ; end patch
    mov rcx, [r15+G_CODE_LEN]
    call set_patch_target
    ret

parse_match:
    call next_tok                       ; consume 'match'
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr                     ; eax = Result tag
    cmp qword [r15+G_EXPR_TYPE], TY_RESULT
    jne .bad_result
    mov rax, TK_RPAREN
    call expect
    mov rax, TK_LBRACE
    call expect                         ; consume the match body '{'
    mov r10, [r15+G_EXPR_BASE]          ; base of [tag][payload]
    push r10                            ; keep base across both arms

    EB 0x85                             ; test eax,eax (Ok tag = 0, Err tag = 1)
    EB 0xC0
    EB 0x0F                             ; jnz err_arm
    EB 0x85
    E4 0
    xor eax, eax
    xor ecx, ecx
    call add_patch
    mov rax, [r15+G_LAST_PATCH]
    push rax                            ; err patch

    ; ---- Ok arm -----------------------------------------------------------
    cmp qword [r13+TK_KIND], TK_IDENT
    jne .bad_arm
    mov rbx, [r13+TK_VAL]               ; arm constructor hash
    mov rax, TK_IDENT
    call expect
    mov rax, [hash_ok]
    cmp rbx, rax
    jne .bad_arm
    mov rax, TK_LPAREN
    call expect
    cmp qword [r13+TK_KIND], TK_IDENT
    jne .bad_arm
    mov rbx, [r13+TK_VAL]               ; bound name hash
    mov rax, TK_IDENT
    call expect
    mov rax, TK_RPAREN
    call expect
    mov rax, TK_FATARROW
    call expect
    mov rax, TK_LBRACE
    call expect
    mov rax, rbx
    mov rcx, TY_INT
    xor rdx, rdx
    call add_sym                        ; new slot for the copied payload
    push rax                            ; bound slot
    mov r11, [rsp]                      ; bound slot
    mov r10, [rsp+16]                   ; Result base (under err patch)
    mov rax, r10
    add rax, 8
    call emit_load_disp32               ; eax = payload copy
    mov rax, r11
    call emit_store_eax_disp32          ; deep copy into new slot
    pop rax                             ; drop bound slot
    call parse_block_body

    EB 0xE9                             ; jmp end
    E4 0
    xor eax, eax
    xor ecx, ecx
    call add_patch
    mov rax, [r15+G_LAST_PATCH]
    push rax                            ; end patch

    mov rcx, [r15+G_CODE_LEN]           ; err_arm starts here
    mov rax, [rsp+8]
    call set_patch_target

    ; ---- Err arm ----------------------------------------------------------
    cmp qword [r13+TK_KIND], TK_IDENT
    jne .bad_arm
    mov rbx, [r13+TK_VAL]               ; arm constructor hash
    mov rax, TK_IDENT
    call expect
    mov rax, [hash_err]
    cmp rbx, rax
    jne .bad_arm
    mov rax, TK_LPAREN
    call expect
    cmp qword [r13+TK_KIND], TK_IDENT
    jne .bad_arm
    mov rbx, [r13+TK_VAL]               ; bound name hash
    mov rax, TK_IDENT
    call expect
    mov rax, TK_RPAREN
    call expect
    mov rax, TK_FATARROW
    call expect
    mov rax, TK_LBRACE
    call expect
    mov rax, rbx
    mov rcx, TY_INT
    xor rdx, rdx
    call add_sym                        ; new slot for the copied payload
    push rax                            ; bound slot
    mov r11, [rsp]                      ; bound slot
    mov r10, [rsp+24]                   ; Result base (under end + err patches)
    mov rax, r10
    add rax, 8
    call emit_load_disp32               ; eax = payload copy
    mov rax, r11
    call emit_store_eax_disp32          ; deep copy into new slot
    pop rax                             ; drop bound slot
    call parse_block_body

    mov rcx, [r15+G_CODE_LEN]           ; end label starts here
    mov rax, [rsp]
    call set_patch_target
    pop rax                             ; end patch
    pop rax                             ; err patch
    pop rax                             ; Result base
    mov rax, TK_RBRACE
    call expect
    ret
.bad_result:
    mov rbx, msg_match_result
    mov r12, msg_match_result.len
    call fatal
.bad_arm:
    mov rbx, msg_match_arm
    mov r12, msg_match_arm.len
    call fatal

parse_while:
    call next_tok                       ; consume 'while'
    mov rax, [r15+G_CODE_LEN]
    push rax                            ; loop start (stack-local)
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr
    mov rax, TK_RPAREN
    call expect
    EB 0x85
    EB 0xC0
    EB 0x0F                             ; jz end_label
    EB 0x84
    E4 0
    xor eax, eax
    xor ecx, ecx
    call add_patch
    mov rax, [r15+G_LAST_PATCH]
    push rax                            ; end patch
    mov rax, TK_LBRACE
    call expect
    call parse_block_body
    pop rdx                             ; rdx = end patch
    pop rcx                             ; rcx = loop start
    push rdx                            ; keep end patch across add_patch
    EB 0xE9                             ; jmp loop_start
    E4 0
    xor eax, eax
    call add_patch
    pop rax                             ; end patch
    mov rcx, [r15+G_CODE_LEN]
    call set_patch_target
    ret

parse_for:
    call next_tok                       ; consume 'for'
    mov rax, TK_LPAREN
    call expect
    call parse_statement                ; init; (consumes its ';')
    mov rax, [r15+G_CODE_LEN]
    push rax                            ; loop start
    cmp qword [r13+TK_KIND], TK_SEMI
    je .no_cond
    mov r12d, 1
    call parse_expr
    mov rax, TK_SEMI
    call expect
    EB 0x85
    EB 0xC0
    EB 0x0F                             ; jz end_label
    EB 0x84
    E4 0
    xor eax, eax
    xor ecx, ecx
    call add_patch
    mov rax, [r15+G_LAST_PATCH]
    push rax                            ; end patch
    jmp .after_cond
.no_cond:
    call next_tok                       ; consume the second ';'
    push qword 0                        ; no condition -> no end patch
.after_cond:
    ; Source order is init;cond;step){body}, but generated order must be
    ; init; cond; body; step; jmp cond. Step position is kept on the stack.
    mov rax, [r15+G_TOK_POS]
    push rax                            ; step_pos
    mov rcx, [r15+G_TOK_POS]
.scan_rparen:
    mov rax, rcx
    call tok_at
    mov rdx, [rax+TK_KIND]
    cmp rdx, TK_RPAREN
    je .found_rparen
    cmp rdx, TK_EOF
    je .bad
    inc rcx
    jmp .scan_rparen
.found_rparen:
    inc rcx
.scan_lbrace:
    mov rax, rcx
    call tok_at
    mov rdx, [rax+TK_KIND]
    cmp rdx, TK_LBRACE
    je .found_lbrace
    cmp rdx, TK_EOF
    je .bad
    inc rcx
    jmp .scan_lbrace
.found_lbrace:
    inc rcx
    mov [r15+G_TOK_POS], rcx
    call cur_tok
    mov r13, rax
    mov [r15+G_ERR_TOK], r13
    call parse_block_body               ; emits the loop body first
    mov rax, [r15+G_TOK_POS]            ; token after '}'
    push rax                            ; after_body_pos
    pop rdx                             ; rdx = after_body_pos
    pop rcx                             ; rcx = step_pos
    push rdx                            ; keep after_body_pos across parse_statement
    mov [r15+G_TOK_POS], rcx
    call cur_tok
    mov r13, rax
    mov [r15+G_ERR_TOK], r13
    call parse_statement                ; then emit the step expression
    pop rdx                             ; restore after_body_pos
    mov [r15+G_TOK_POS], rdx
    call cur_tok
    mov r13, rax
    mov [r15+G_ERR_TOK], r13
    pop rdx                             ; rdx = end patch (0 when unconditional)
    pop rcx                             ; rcx = loop start
    push rdx
    EB 0xE9                             ; jmp loop_start
    E4 0
    xor eax, eax
    call add_patch
    pop rax                             ; end patch
    test rax, rax
    jz .done
    mov rcx, [r15+G_CODE_LEN]
    call set_patch_target
.done:
    ret
.bad:
    mov rbx, msg_rbrace
    mov r12, msg_rbrace.len
    call fatal

skip_result_type:                       ; ':' already behind us, '=' still ahead
    cmp qword [r13+TK_KIND], TK_IDENT
    jne .bad
    mov rax, [r13+TK_VAL]
    cmp rax, [hash_result]
    jne .bad
.loop:
    call next_tok
    cmp qword [r13+TK_KIND], TK_EQ
    je .done
    cmp qword [r13+TK_KIND], TK_EOF
    je .bad
    jmp .loop
.done:
    ret
.bad:
    mov rbx, msg_bad_result
    mov r12, msg_bad_result.len
    call fatal

parse_let:
    call next_tok                       ; consume 'let'
    mov qword [r15+G_LET_TYPED], 0
    cmp qword [r13+TK_KIND], TK_IDENT
    je .name_ok
    mov rbx, msg_ident
    mov r12, msg_ident.len
    call fatal
.name_ok:
    mov rbx, [r13+TK_VAL]               ; name hash
    mov [r15+G_LET_HASH], rbx           ; parse_expr may clobber rbx
    call next_tok
    cmp qword [r13+TK_KIND], TK_COLON
    jne .let_eq
    mov qword [r15+G_LET_TYPED], 1
    call next_tok                       ; consume ':'
    call skip_result_type               ; consumes Result[T, E], leaves '='
.let_eq:
    mov rax, TK_EQ
    call expect
    mov r12d, 1
    call parse_expr                     ; generated eax holds value
    mov rax, [r15+G_LET_HASH]
    mov rcx, [r15+G_EXPR_TYPE]
    mov rdx, [r15+G_EXPR_AUX]
    call add_sym                        ; rax = negative stack displacement
    mov rcx, rax                        ; keep the displacement across type checks
    mov r8, [r15+G_EXPR_TYPE]
    cmp r8, TY_ARRAY
    je .aggregate
    cmp r8, TY_SLICE
    je .aggregate
    cmp r8, TY_STRUCT
    je .aggregate
    cmp r8, TY_RESULT
    je .aggregate
    cmp r8, TY_PTR
    je .ptr_store
    mov rax, rcx
    call emit_store_eax_disp32           ; disp32: 32 locals exceed disp8 range
    ret
.ptr_store:
    mov rax, rcx
    call emit_store_rax_disp32           ; pointers are full 64-bit addresses
    ret
.aggregate:
    ; The value in eax is already the base address of the inline aggregate.
    ; Point the symbol at that block instead of storing a pointer to it.
    mov rax, [r15+G_LET_HASH]
    call lookup_entry
    mov rdx, [r15+G_EXPR_BASE]
    mov [rax+8], rdx
    ret

parse_print:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr
    mov rax, TK_RPAREN
    call expect
    EB 0x48                             ; mov rdi,rax (full 64-bit value)
    EB 0x89
    EB 0xC7
    cmp qword [r15+G_EXPR_TYPE], TY_STR
    jne .print_int
    EB 0xBE                             ; mov esi,imm32 (string length)
    mov eax, [r15+G_EXPR_AUX]
    call emit_dword
    CALL_LABEL LBL_PRINT_STR
    ret
.print_int:
    CALL_LABEL LBL_PRINT
    ret

parse_exit:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr
    mov rax, TK_RPAREN
    call expect
    call emit_process_exit
    ret

; Pratt expression parser. r12d = minimum precedence.
parse_expr:
    push r12                            ; save caller's scratch r12
    push r12                            ; [rsp] = this level's min precedence
    call parse_primary                  ; may clobber r12, slot keeps precedence safe
.ploop:
    mov r12, [rsp]                      ; reload min precedence after any nested parse
    mov rax, [r13+TK_KIND]
    cmp rax, TK_OROR
    je .oror
    cmp rax, TK_ANDAND
    je .andand
    cmp rax, TK_EQEQ
    je .eqeq
    cmp rax, TK_NE
    je .ne
    cmp rax, TK_LT
    je .lt
    cmp rax, TK_LE
    je .le
    cmp rax, TK_GT
    je .gt
    cmp rax, TK_GE
    je .ge
    cmp rax, TK_PLUS
    je .plus
    cmp rax, TK_MINUS
    je .minus
    cmp rax, TK_STAR
    je .star
    cmp rax, TK_SLASH
    je .slash
    cmp rax, TK_PCT
    je .pct
    cmp rax, TK_PIPE
    je .bit_or
    cmp rax, TK_CARET
    je .bit_xor
    cmp rax, TK_AMP
    je .bit_and
    cmp rax, TK_SHL
    je .bit_shl
    cmp rax, TK_SHR
    je .bit_shr
    add rsp, 8                          ; drop this level's precedence slot
    pop r12
    ret
.plus:
    cmp r12d, 5
    jg .done_op
    EB 0x50                             ; push rax (save lhs)
    call next_tok
    mov r12d, 6
    call parse_expr
    pop r12                             ; restore this level's min precedence
    push r12
    EB 0x48                             ; mov rdx,rax
    EB 0x89                             ; mov edx,eax
    EB 0xC2
    EB 0x58                             ; pop rax
    EB 0x48                             ; mov rcx,rdx
    EB 0x89                             ; mov ecx,edx
    EB 0xD1
    EB 0x48                             ; add rax,rcx (64-bit)
    EB 0x01                             ; add eax,ecx
    EB 0xC8
    jmp .ploop
.minus:
    cmp r12d, 5
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 6
    call parse_expr
    pop r12                             ; restore this level's min precedence
    push r12
    EB 0x48                             ; mov rdx,rax
    EB 0x89
    EB 0xC2
    EB 0x58
    EB 0x48                             ; mov rcx,rdx
    EB 0x89
    EB 0xD1
    EB 0x48                             ; sub rax,rcx (64-bit)
    EB 0x29                             ; sub eax,ecx
    EB 0xC8
    jmp .ploop
.star:
    cmp r12d, 6
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 7
    call parse_expr
    pop r12                             ; restore this level's min precedence
    push r12
    EB 0x48                             ; mov rdx,rax
    EB 0x89
    EB 0xC2
    EB 0x58
    EB 0x48                             ; mov rcx,rdx
    EB 0x89
    EB 0xD1
    EB 0x48
    EB 0x0F
    EB 0xAF
    EB 0xC1
    jmp .ploop
.slash:
    cmp r12d, 6
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 7
    call parse_expr
    pop r12                             ; restore this level's min precedence
    push r12
    EB 0x89
    EB 0xC2
    EB 0x58
    EB 0x89
    EB 0xD1
    EB 0x48
    EB 0x99
    EB 0x48
    EB 0xF7
    EB 0xF9
    jmp .ploop
.pct:
    cmp r12d, 6
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 7
    call parse_expr
    pop r12                             ; restore this level's min precedence
    push r12
    EB 0x89
    EB 0xC2
    EB 0x58
    EB 0x89
    EB 0xD1
    EB 0x48
    EB 0x99
    EB 0x48
    EB 0xF7
    EB 0xF9
    EB 0x48
    EB 0x89                             ; mov eax,edx
    EB 0xD0
    jmp .ploop

.bit_or:
    cmp r12d, 3
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 4
    call parse_expr
    pop r12
    push r12
    EB 0x48                             ; mov rdx,rax
    EB 0x89
    EB 0xC2
    EB 0x58
    EB 0x48                             ; mov rcx,rdx
    EB 0x89
    EB 0xD1
    EB 0x48                             ; or rax,rcx (64-bit)
    EB 0x09                             ; or eax,ecx
    EB 0xC8
    jmp .ploop
.bit_xor:
    cmp r12d, 3
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 4
    call parse_expr
    pop r12
    push r12
    EB 0x48                             ; mov rdx,rax
    EB 0x89
    EB 0xC2
    EB 0x58
    EB 0x48                             ; mov rcx,rdx
    EB 0x89
    EB 0xD1
    EB 0x48                             ; xor rax,rcx (64-bit)
    EB 0x31                             ; xor eax,ecx
    EB 0xC8
    jmp .ploop
.bit_and:
    cmp r12d, 4
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 5
    call parse_expr
    pop r12
    push r12
    EB 0x48                             ; mov rdx,rax
    EB 0x89
    EB 0xC2
    EB 0x58
    EB 0x48                             ; mov rcx,rdx
    EB 0x89
    EB 0xD1
    EB 0x48                             ; and rax,rcx (64-bit)
    EB 0x21                             ; and eax,ecx
    EB 0xC8
    jmp .ploop
.bit_shl:
    cmp r12d, 6
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 7
    call parse_expr
    pop r12
    push r12
    EB 0x48                             ; mov rdx,rax (full 64-bit rhs)
    EB 0x89
    EB 0xC2
    EB 0x58
    EB 0x48                             ; mov rcx,rdx
    EB 0x89
    EB 0xD1
    EB 0x48                             ; shl rax,cl
    EB 0xD3
    EB 0xE0
    jmp .ploop
.bit_shr:
    cmp r12d, 6
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 7
    call parse_expr
    pop r12
    push r12
    EB 0x48                             ; mov rdx,rax (full 64-bit rhs)
    EB 0x89
    EB 0xC2
    EB 0x58
    EB 0x48                             ; mov rcx,rdx
    EB 0x89
    EB 0xD1
    EB 0x48                             ; sar rax,cl
    EB 0xD3
    EB 0xF8
    jmp .ploop

; Common part of every binary operator: lhs in eax (pushed), rhs just parsed.
.bin_tail:
    pop r12                             ; restore this level's min precedence
    push r12
    EB 0x89                             ; mov edx,eax
    EB 0xC2
    EB 0x58                             ; pop rax (lhs)
    EB 0x89                             ; mov ecx,edx (rhs)
    EB 0xD1
    ret

.oror:
    cmp r12d, 1
    jg .done_op
    ; Short-circuit ||: if lhs is true, skip the rhs completely.
    ; Generated: test lhs; jnz true; <rhs>; setnz; jmp end; true: mov eax,1; end:
    EB 0x85                             ; test eax,eax (lhs)
    EB 0xC0
    EB 0x0F                             ; jnz true_label
    EB 0x85
    E4 0
    xor eax, eax
    xor ecx, ecx
    call add_patch
    mov rax, [r15+G_LAST_PATCH]
    push rax                            ; patch A survives nested parse_expr
    call next_tok
    mov r12d, 2
    call parse_expr                     ; rhs -> eax (only when lhs was false)
    pop r10                             ; patch A
    EB 0x85                             ; test eax,eax (rhs)
    EB 0xC0
    EB 0x0F                             ; setnz al
    EB 0x95
    EB 0xC0
    EB 0x0F                             ; movzx eax,al
    EB 0xB6
    EB 0xC0
    EB 0xE9                             ; jmp end_label
    E4 0
    xor eax, eax
    xor ecx, ecx
    call add_patch
    mov r11, [r15+G_LAST_PATCH]         ; patch B
    mov rcx, [r15+G_CODE_LEN]           ; true_label = here
    mov rax, r10
    call set_patch_target
    EB 0xB8                             ; mov eax,1
    E4 1
    mov rcx, [r15+G_CODE_LEN]           ; end_label = here
    mov rax, r11
    call set_patch_target
    mov r12d, 2
    jmp .ploop
.andand:
    cmp r12d, 2
    jg .done_op
    ; Short-circuit &&: if lhs is false, skip the rhs completely.
    ; Generated: test lhs; jz false; <rhs>; setnz; jmp end; false: xor eax,eax; end:
    EB 0x85                             ; test eax,eax (lhs)
    EB 0xC0
    EB 0x0F                             ; jz false_label
    EB 0x84
    E4 0
    xor eax, eax
    xor ecx, ecx
    call add_patch
    mov rax, [r15+G_LAST_PATCH]
    push rax                            ; patch A survives nested parse_expr
    call next_tok
    mov r12d, 3
    call parse_expr                     ; rhs -> eax (only when lhs was true)
    pop r10                             ; patch A
    EB 0x85                             ; test eax,eax (rhs)
    EB 0xC0
    EB 0x0F                             ; setnz al
    EB 0x95
    EB 0xC0
    EB 0x0F                             ; movzx eax,al
    EB 0xB6
    EB 0xC0
    EB 0xE9                             ; jmp end_label
    E4 0
    xor eax, eax
    xor ecx, ecx
    call add_patch
    mov r11, [r15+G_LAST_PATCH]         ; patch B
    mov rcx, [r15+G_CODE_LEN]           ; false_label = here
    mov rax, r10
    call set_patch_target
    EB 0x31                             ; xor eax,eax
    EB 0xC0
    mov rcx, [r15+G_CODE_LEN]           ; end_label = here
    mov rax, r11
    call set_patch_target
    mov r12d, 3
    jmp .ploop
.eqeq:
    cmp r12d, 3
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 4
    call parse_expr
    call .bin_tail
    EB 0x39
    EB 0xC8
    EB 0x0F
    EB 0x94
    EB 0xC0
    EB 0x0F
    EB 0xB6
    EB 0xC0
    jmp .ploop
.ne:
    cmp r12d, 3
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 4
    call parse_expr
    call .bin_tail
    EB 0x39
    EB 0xC8
    EB 0x0F
    EB 0x95
    EB 0xC0
    EB 0x0F
    EB 0xB6
    EB 0xC0
    jmp .ploop
.lt:
    cmp r12d, 4
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 5
    call parse_expr
    call .bin_tail
    EB 0x39
    EB 0xC8
    EB 0x0F
    EB 0x9C
    EB 0xC0
    EB 0x0F
    EB 0xB6
    EB 0xC0
    jmp .ploop
.le:
    cmp r12d, 4
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 5
    call parse_expr
    call .bin_tail
    EB 0x39
    EB 0xC8
    EB 0x0F
    EB 0x9E
    EB 0xC0
    EB 0x0F
    EB 0xB6
    EB 0xC0
    jmp .ploop
.gt:
    cmp r12d, 4
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 5
    call parse_expr
    call .bin_tail
    EB 0x39
    EB 0xC8
    EB 0x0F
    EB 0x9F
    EB 0xC0
    EB 0x0F
    EB 0xB6
    EB 0xC0
    jmp .ploop
.ge:
    cmp r12d, 4
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 5
    call parse_expr
    call .bin_tail
    EB 0x39
    EB 0xC8
    EB 0x0F
    EB 0x9D
    EB 0xC0
    EB 0x0F
    EB 0xB6
    EB 0xC0
    jmp .ploop
.done_op:
    add rsp, 8                          ; drop this level's precedence slot
    pop r12                             ; restore caller's r12
    call set_int_type
    ret

parse_primary:
    mov rax, [r13+TK_KIND]
    cmp rax, TK_INT
    je .int
    cmp rax, TK_TRUE
    je .true
    cmp rax, TK_FALSE
    je .false
    cmp rax, TK_NULL
    je .null
    cmp rax, TK_STR
    je .str
    cmp rax, TK_BANG
    je .bang
    cmp rax, TK_AMP
    je .amp
    cmp rax, TK_TILDE
    je .tilde
    cmp rax, TK_MINUS
    je .neg
    cmp rax, TK_STAR
    je .star
    cmp rax, TK_LBRACKET
    je .array
    cmp rax, TK_LENKW
    je .len
    cmp rax, TK_IDENT
    je .ident
    cmp rax, TK_LPAREN
    je .paren
    mov rbx, msg_expr
    mov r12, msg_expr.len
    call fatal

.int:
    mov eax, [r13+TK_VAL]
    call emit_mov_eax_imm
    call next_tok
    call set_int_type
    ret
.true:
    EB 0xB8
    E4 1
    call next_tok
    call set_int_type
    ret
.false:
    EB 0xB8
    E4 0
    call next_tok
    call set_int_type
    ret
.null:
    EB 0xB8
    E4 0
    call next_tok
    mov qword [r15+G_EXPR_TYPE], TY_PTR
    mov qword [r15+G_EXPR_AUX], 0
    ret
.bang:
    push r12
    call next_tok
    mov r12d, 7
    call parse_expr
    pop r12
    EB 0x85                             ; test eax,eax
    EB 0xC0
    EB 0x0F                             ; sete al
    EB 0x94
    EB 0xC0
    EB 0x0F                             ; movzx eax,al
    EB 0xB6
    EB 0xC0
    call set_int_type
    ret
.str:
    mov rax, [r13+TK_VAL]
    call emit_data_addr                 ; mov eax, address of decoded bytes
    mov eax, dword [r13+TK_LEN]
    mov [r15+G_EXPR_AUX], rax
    mov qword [r15+G_EXPR_TYPE], TY_STR
    call next_tok
    cmp qword [r13+TK_KIND], TK_LBRACKET
    je .str_index
    ret
.str_index:
    EB 0x50                             ; push rax (string base)
    call next_tok
    mov r12d, 1
    call parse_expr
    EB 0x89                             ; mov ecx,eax (byte index)
    EB 0xC1
    call emit_pop_rcx
    call emit_add_rax_rcx
    call emit_loadzx_eax_ptr
    mov rax, TK_RBRACKET
    call expect
    call set_int_type
    ret
.tilde:
    push r12
    call next_tok
    mov r12d, 7
    call parse_expr
    pop r12
    EB 0x48                             ; not rax
    EB 0xF7
    EB 0xD0
    call set_int_type
    ret
.neg:
    push r12
    call next_tok
    mov r12d, 7
    call parse_expr
    pop r12
    EB 0x48                             ; neg rax
    EB 0xF7
    EB 0xD8
    call set_int_type
    ret
.amp:
    call next_tok
    cmp qword [r13+TK_KIND], TK_IDENT
    jne .bad_ident
    mov rax, [r13+TK_VAL]
    call lookup_entry
    cmp rax, -1
    je .bad_ident
    mov r8, rax
    mov rax, [r8+8]
    call emit_lea_disp32
    mov rax, [r8+16]                    ; pointee type
    mov [r15+G_EXPR_AUX], rax
    mov qword [r15+G_EXPR_TYPE], TY_PTR
    call next_tok
    ret
.star:
    call next_tok
    mov r12d, 7
    call parse_expr
    call emit_load_eax_ptr
    call set_int_type
    ret
.array:
    ; count elements first so the whole array occupies one contiguous block
    mov rax, [r15+G_TOK_POS]
    inc rax
    mov rcx, rax
    xor r8, r8                          ; bracket nesting depth
    mov r9, 1                           ; element count
.arr_count:
    mov rax, rcx
    call tok_at
    mov rdx, [rax+TK_KIND]
    cmp rdx, TK_EOF
    je .bad_expr
    cmp rdx, TK_LBRACKET
    je .arr_nest_in
    cmp rdx, TK_RBRACKET
    je .arr_nest_out
    cmp rdx, TK_COMMA
    jne .arr_scan_next
    test r8, r8
    jnz .arr_scan_next
    inc r9
.arr_scan_next:
    inc rcx
    jmp .arr_count
.arr_nest_in:
    inc r8
    inc rcx
    jmp .arr_count
.arr_nest_out:
    test r8, r8
    jnz .arr_nest_dec
    jmp .arr_count_done
.arr_nest_dec:
    dec r8
    inc rcx
    jmp .arr_count
.arr_count_done:
    mov rax, r9
    call alloc_slots
    mov [r15+G_EXTRA_A], rax            ; base displacement
    mov [r15+G_EXTRA_B], r9             ; element count
    mov qword [r15+G_EXTRA_C], 0        ; current element index
    call next_tok                       ; consume '['
.arr_loop:
    mov r12d, 1
    call parse_expr
    mov rax, [r15+G_EXTRA_A]
    mov rcx, [r15+G_EXTRA_C]
    shl rcx, 3
    add rax, rcx
    call emit_store_eax_disp32
    inc qword [r15+G_EXTRA_C]
    cmp qword [r13+TK_KIND], TK_COMMA
    jne .arr_finish
    call next_tok
    jmp .arr_loop
.arr_finish:
    mov rax, TK_RBRACKET
    call expect
    mov rax, [r15+G_EXTRA_A]
    mov [r15+G_EXPR_BASE], rax
    call emit_lea_disp32
    mov rax, [r15+G_EXTRA_B]
    mov [r15+G_EXPR_AUX], rax
    mov qword [r15+G_EXPR_TYPE], TY_ARRAY
    ret
.len:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    cmp qword [r13+TK_KIND], TK_STR
    je .len_str
    cmp qword [r13+TK_KIND], TK_IDENT
    je .len_ident
    jmp .bad_expr
.len_str:
    mov eax, [r13+TK_LEN]
    call emit_mov_eax_imm
    call next_tok
    jmp .len_done
.len_ident:
    mov rax, [r13+TK_VAL]
    call lookup_entry
    cmp rax, -1
    je .bad_ident
    mov r8, rax
    mov rax, [r8+16]
    cmp rax, TY_SLICE
    je .len_slice
    mov rax, [r8+24]
    call emit_mov_eax_imm
    jmp .len_next
.len_slice:
    mov rax, [r8+8]
    add rax, 8
    call emit_load_disp32
.len_next:
    call next_tok
.len_done:
    mov rax, TK_RPAREN
    call expect
    call set_int_type
    ret
.ident:
    cmp qword [r13+32+TK_KIND], TK_LPAREN
    je .call
    cmp qword [r13+32+TK_KIND], TK_LBRACE
    je .struct_lit
    cmp qword [r13+32+TK_KIND], TK_LBRACKET
    je .index_pre
    cmp qword [r13+32+TK_KIND], TK_DOT
    je .field
    mov rax, [r13+TK_VAL]
    call lookup_const
    cmp rax, -1
    je .not_const
    mov eax, [rax+8]                    ; constants fold into an immediate
    call emit_mov_eax_imm
    call next_tok
    call set_int_type
    ret
.not_const:
    mov rax, [r13+TK_VAL]
    call lookup_entry
    cmp rax, -1
    je .bad_ident
    mov r8, rax
    mov rax, [r8+16]
    cmp rax, TY_ARRAY
    je .ident_aggregate
    cmp rax, TY_SLICE
    je .ident_aggregate
    cmp rax, TY_STRUCT
    je .ident_aggregate
    cmp rax, TY_RESULT
    je .ident_result
    cmp rax, TY_PTR
    je .ident_ptr
    mov rax, [r8+8]
    call emit_load_disp32
    jmp .ident_type
.ident_ptr:
    mov rax, [r8+8]
    call emit_load_qword_disp32
    jmp .ident_type
.ident_aggregate:
    mov rax, [r8+8]
    mov [r15+G_EXPR_BASE], rax
    call emit_lea_disp32
    jmp .ident_type
.ident_result:
    mov rax, [r8+8]                    ; Result occupies two slots: tag, payload
    mov [r15+G_EXPR_BASE], rax
    call emit_load_disp32               ; eax = tag
.ident_type:
    mov rax, [r8+16]
    mov [r15+G_EXPR_TYPE], rax
    mov rax, [r8+24]
    mov [r15+G_EXPR_AUX], rax
    call next_tok
    ret
.bad_ident:
    mov rbx, msg_unknown_var
    mov r12, msg_unknown_var.len
    call fatal
.bad_expr:
    mov rbx, msg_expr
    mov r12, msg_expr.len
    call fatal
.field:
    mov rax, [r13+TK_VAL]
    call lookup_entry
    cmp rax, -1
    je .bad_ident
    mov r8, rax
    cmp qword [r8+16], TY_STRUCT
    jne .bad_ident
    mov rax, [r8+24]
    mov [r15+G_EXTRA_A], rax            ; struct index
    mov rax, [r8+8]
    mov [r15+G_EXTRA_B], rax            ; struct base displacement
    call next_tok
    mov rax, TK_DOT
    call expect
    cmp qword [r13+TK_KIND], TK_IDENT
    jne .bad_ident
    mov rbx, [r13+TK_VAL]
    mov rax, [r15+G_EXTRA_A]
    call find_field
    cmp rax, -1
    je .bad_ident
    add rax, [r15+G_EXTRA_B]
    call emit_load_disp32
    call next_tok
    call set_int_type
    ret
.struct_lit:
    mov rax, [r13+TK_VAL]
    mov rbx, rax                        ; keep struct hash for later checks
    call find_struct
    cmp rax, -1
    je .bad_struct
    mov [r15+G_LIT_STRUCT], rax         ; struct index in a slot parse_expr never touches
    lea rdx, [r15+ARENA_STRUCTS]
    imul r8, rax, ST_SIZE
    add rdx, r8
    mov rcx, [rdx+ST_COUNT]
    mov [r15+G_EXTRA_C], rcx            ; field count
    mov rax, rcx
    call alloc_slots
    mov [r15+G_LIT_BASE], rax           ; base displacement in a parse_expr-safe slot
    call next_tok                       ; consume struct name
    mov rax, TK_LBRACE
    call expect
.sl_loop:
    cmp qword [r13+TK_KIND], TK_RBRACE
    je .sl_finish
    cmp qword [r13+TK_KIND], TK_IDENT
    jne .bad_struct
    mov rax, [r13+TK_VAL]
    mov [r15+G_FIELD_HASH], rax         ; field hash survives parse_expr
    mov rax, [r15+G_LIT_STRUCT]
    mov [r15+G_FIELD_STRUCT], rax       ; struct index survives parse_expr
    call next_tok
    mov rax, TK_COLON
    call expect
    mov r12d, 1
    call parse_expr
    mov rax, [r15+G_FIELD_STRUCT]
    mov rbx, [r15+G_FIELD_HASH]
    call find_field
    cmp rax, -1
    je .bad_struct
    add rax, [r15+G_LIT_BASE]
    call emit_store_eax_disp32
    cmp qword [r13+TK_KIND], TK_COMMA
    jne .sl_finish
    call next_tok
    jmp .sl_loop
.sl_finish:
    mov rax, TK_RBRACE
    call expect
    mov rax, [r15+G_LIT_BASE]
    mov [r15+G_EXPR_BASE], rax
    call emit_lea_disp32
    mov rax, [r15+G_LIT_STRUCT]
    mov [r15+G_EXPR_AUX], rax
    mov qword [r15+G_EXPR_TYPE], TY_STRUCT
    ret
.bad_struct:
    mov rbx, msg_badstruct
    mov r12, msg_badstruct.len
    call fatal
.index_pre:
    mov rax, [r13+TK_VAL]
    call lookup_entry
    cmp rax, -1
    je .bad_ident
    mov r8, rax
    mov rax, [r8+8]
    mov [r15+G_EXTRA_A], rax            ; symbol displacement
    push rax                            ; keep metadata across parse_expr
    mov rax, [r8+16]
    mov [r15+G_EXTRA_B], rax            ; symbol type
    push rax
    mov rax, [r8+24]
    mov [r15+G_EXTRA_C], rax            ; symbol aux (array length)
    push rax
    call next_tok
    mov rax, TK_LBRACKET
    call expect
    mov r12d, 1
    call parse_expr                     ; low bound / index
    pop r10                             ; aux
    pop r11                             ; type
    pop r9                              ; displacement
    cmp qword [r13+TK_KIND], TK_COLON
    je .slice_hi
    cmp r11, TY_ARRAY
    je .idx_guard_array
    cmp r11, TY_SLICE
    je .idx_guard_slice
    cmp r11, TY_STR
    je .idx_push
    jmp .bad_ident
.idx_guard_array:
    call emit_bounds_guard_imm          ; r10 already holds the array length
    jmp .idx_push
.idx_guard_slice:
    mov rax, r9
    add rax, 8
    mov r10, rax
    call emit_bounds_guard_mem
.idx_push:
    EB 0x50                             ; push rax (index)
    cmp r11, TY_ARRAY                   ; use r11, not rbx (parse_assign owns rbx)
    je .idx_array
    cmp r11, TY_SLICE
    je .idx_slice
    cmp r11, TY_STR
    je .idx_str
    jmp .bad_ident
.idx_array:
    mov rax, [r15+G_EXTRA_A]
    call emit_lea_disp32
    jmp .idx_tail_shift
.idx_slice:
    mov rax, [r15+G_EXTRA_A]
    call emit_load_qword_disp32
    jmp .idx_tail_shift
.idx_str:
    mov rax, [r15+G_EXTRA_A]
    call emit_load_disp32
    jmp .idx_tail_noshift
.idx_tail_shift:
    call emit_pop_rcx
    call emit_shl_rcx_3
    call emit_add_rax_rcx
    call emit_load_eax_ptr
    jmp .idx_done
.idx_tail_noshift:
    call emit_pop_rcx
    call emit_add_rax_rcx
    call emit_loadzx_eax_ptr
.idx_done:
    mov rax, TK_RBRACKET
    call expect
    call set_int_type
    ret
.slice_hi:
    mov rax, 4
    call alloc_slots
    mov [r15+G_EXTRA_D], rax            ; slice descriptor displacement
    mov rax, [r15+G_EXTRA_D]
    add rax, 16
    call emit_store_eax_disp32           ; save low bound (still in eax)
    call next_tok
    mov r12d, 1
    call parse_expr                     ; high bound
    mov rax, [r15+G_EXTRA_D]
    add rax, 24
    call emit_store_eax_disp32
    mov rax, TK_RBRACKET
    call expect
    mov rax, [r15+G_EXTRA_D]
    add rax, 16
    call emit_load_disp32                ; eax = low
    mov rbx, [r15+G_EXTRA_B]
    cmp rbx, TY_STR
    je .slice_noshift
    call emit_shl_eax_3
.slice_noshift:
    call emit_mov_rdx_rax
    mov rbx, [r15+G_EXTRA_B]
    cmp rbx, TY_ARRAY
    je .slice_src_array
    cmp rbx, TY_SLICE
    je .slice_src_slice
    cmp rbx, TY_STR
    je .slice_src_str
    jmp .bad_ident
.slice_src_array:
    mov rax, [r15+G_EXTRA_A]
    call emit_lea_disp32
    jmp .slice_base_done
.slice_src_slice:
    mov rax, [r15+G_EXTRA_D]
    call emit_load_qword_disp32
    jmp .slice_base_done
.slice_src_str:
    mov rax, [r15+G_EXTRA_A]
    call emit_load_disp32
.slice_base_done:
    call emit_add_rax_rdx
    mov rax, [r15+G_EXTRA_D]
    call emit_store_rax_disp32
    mov rax, [r15+G_EXTRA_D]
    add rax, 24
    call emit_load_disp32                ; eax = high
    mov rax, [r15+G_EXTRA_D]
    add rax, 16
    call emit_sub_eax_disp32             ; high - low
    mov rax, [r15+G_EXTRA_D]
    add rax, 8
    call emit_store_eax_disp32
    mov rax, [r15+G_EXTRA_D]
    mov [r15+G_EXPR_BASE], rax
    call emit_lea_disp32
    mov qword [r15+G_EXPR_TYPE], TY_SLICE
    mov qword [r15+G_EXPR_AUX], 0
    ret
.call:
    mov rax, [r13+TK_VAL]
    cmp rax, [hash_ok]
    je .r_ok
    cmp rax, [hash_err]
    je .r_err
    cmp rax, [hash_is_ok]
    je .r_is_ok
    cmp rax, [hash_is_err]
    je .r_is_err
    cmp rax, [hash_unwrap]
    je .r_unwrap
    cmp rax, [hash_unwrap_err]
    je .r_unwrap_err
    cmp rax, [hash_alloc]
    je .arena_alloc
    cmp rax, [hash_alloc_zero]
    je .arena_alloc_zero
    cmp rax, [hash_argc]
    je .bi_argc
    cmp rax, [hash_argv]
    je .bi_argv
    cmp rax, [hash_get8]
    je .bi_get8
    cmp rax, [hash_put8]
    je .bi_put8
    cmp rax, [hash_get32]
    je .bi_get32
    cmp rax, [hash_put32]
    je .bi_put32
    cmp rax, [hash_get64]
    je .bi_get64
    cmp rax, [hash_put64]
    je .bi_put64
    push rax                            ; function hash, kept across nested calls
    push qword 0                        ; argument count on top
    call next_tok
    mov rax, TK_LPAREN
    call expect
.arg_loop:
    cmp qword [r13+TK_KIND], TK_RPAREN
    je .args_done
    mov r12d, 1
    call parse_expr
    EB 0x50                             ; push rax (argument value)
    inc qword [rsp]                     ; this call's own argument count
    cmp qword [rsp], 6
    jg .too_many_args
    cmp qword [r13+TK_KIND], TK_COMMA
    jne .args_done
    call next_tok
    jmp .arg_loop
.args_done:
    mov rax, TK_RPAREN
    call expect
    cmp qword [rsp], 6
    jg .too_many_args
    ; reverse pops: r9 first, rdi last
    cmp qword [rsp], 6
    jl .p5
    EB 0x41
    EB 0x59                             ; pop r9
.p5:
    cmp qword [rsp], 5
    jl .p4
    EB 0x41
    EB 0x58                             ; pop r8
.p4:
    cmp qword [rsp], 4
    jl .p3
    EB 0x59                             ; pop rcx
.p3:
    cmp qword [rsp], 3
    jl .p2
    EB 0x5A                             ; pop rdx
.p2:
    cmp qword [rsp], 2
    jl .p1
    EB 0x5E                             ; pop rsi
.p1:
    cmp qword [rsp], 0
    je .do_call
    EB 0x5F                             ; pop rdi
.do_call:
    mov rax, [rsp+8]                    ; function hash saved at entry
    cmp qword [r15+G_TARGET], TARGET_PE
    jne .check_builtins
    cmp rax, [hash_write]
    je .pe_builtin_error
    cmp rax, [hash_read]
    je .pe_builtin_error
    cmp rax, [hash_open]
    je .pe_builtin_error
    cmp rax, [hash_close]
    je .pe_builtin_error
    cmp rax, [hash_getpid]
    je .pe_builtin_error
    cmp rax, [hash_time]
    je .pe_builtin_error
    cmp rax, [hash_syscall]
    je .pe_builtin_error
.check_builtins:
    cmp rax, [hash_write]
    je .sys_write
    cmp rax, [hash_read]
    je .sys_read
    cmp rax, [hash_open]
    je .sys_open
    cmp rax, [hash_close]
    je .sys_close
    cmp rax, [hash_getpid]
    je .sys_getpid
    cmp rax, [hash_time]
    je .sys_time
    cmp rax, [hash_syscall]
    je .sys_generic
    call find_func
    cmp rax, -1
    jne .known
    mov rbx, msg_unknown_fn
    mov r12, msg_unknown_fn.len
    call fatal
.known:
    mov r8, rax                         ; E4 (mov eax,0) would zero rax
    CALL_LABEL r8                       ; keep the label index in r8 instead
    add rsp, 16                         ; drop count + saved function hash
    call set_int_type
    ret
.r_ok:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov rax, 2
    call alloc_slots                    ; base of [tag][payload]
    mov [r15+G_EXPR_BASE], rax
    EB 0xB8
    E4 0                                ; tag = Ok
    mov rax, [r15+G_EXPR_BASE]
    call emit_store_eax_disp32
    mov r12d, 1
    call parse_expr                     ; payload in generated eax
    mov rax, [r15+G_EXPR_BASE]
    add rax, 8
    call emit_store_eax_disp32
    mov rax, TK_RPAREN
    call expect
    mov rax, [r15+G_EXPR_BASE]
    call emit_load_disp32               ; expression value = tag
    mov qword [r15+G_EXPR_TYPE], TY_RESULT
    mov qword [r15+G_EXPR_AUX], 0
    ret
.r_err:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov rax, 2
    call alloc_slots
    mov [r15+G_EXPR_BASE], rax
    EB 0xB8
    E4 1                                ; tag = Err
    mov rax, [r15+G_EXPR_BASE]
    call emit_store_eax_disp32
    mov r12d, 1
    call parse_expr
    mov rax, [r15+G_EXPR_BASE]
    add rax, 8
    call emit_store_eax_disp32
    mov rax, TK_RPAREN
    call expect
    mov rax, [r15+G_EXPR_BASE]
    call emit_load_disp32               ; expression value = tag
    mov qword [r15+G_EXPR_TYPE], TY_RESULT
    mov qword [r15+G_EXPR_AUX], 1
    ret
.r_is_ok:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr                     ; leaves the Result tag in eax
    cmp qword [r15+G_EXPR_TYPE], TY_RESULT
    jne .r_bad
    mov rax, TK_RPAREN
    call expect
    EB 0x35
    E4 1                                ; Ok tag 0 -> 1 (true)
    call set_int_type
    ret
.r_is_err:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr
    cmp qword [r15+G_EXPR_TYPE], TY_RESULT
    jne .r_bad
    mov rax, TK_RPAREN
    call expect
    call set_int_type                   ; Err tag is already 1/0
    ret
.r_unwrap:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr
    cmp qword [r15+G_EXPR_TYPE], TY_RESULT
    jne .r_bad
    mov rax, TK_RPAREN
    call expect
    mov rax, [r15+G_EXPR_BASE]
    add rax, 8
    call emit_load_disp32
    call set_int_type
    ret
.r_unwrap_err:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr
    cmp qword [r15+G_EXPR_TYPE], TY_RESULT
    jne .r_bad
    mov rax, TK_RPAREN
    call expect
    mov rax, [r15+G_EXPR_BASE]
    add rax, 8
    call emit_load_disp32
    call set_int_type
    ret
.r_bad:
    mov rbx, msg_result_expr
    mov r12, msg_result_expr.len
    call fatal
; ---- byte/word pointer builtins and argv access (M6) ----------------------
.parse_call_2:                          ; consumes ( expr , expr ) -> rdi, rsi
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr
    EB 0x50                             ; push arg1
    mov rax, TK_COMMA
    call expect
    mov r12d, 1
    call parse_expr
    EB 0x48                             ; mov rsi,rax (arg2)
    EB 0x89
    EB 0xC6
    EB 0x5F                             ; pop rdi (arg1)
    mov rax, TK_RPAREN
    call expect
    ret
.parse_call_3:                          ; consumes ( expr , expr , expr ) -> rdi, rsi, rdx
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr
    EB 0x50                             ; push arg1
    mov rax, TK_COMMA
    call expect
    mov r12d, 1
    call parse_expr
    EB 0x50                             ; push arg2
    mov rax, TK_COMMA
    call expect
    mov r12d, 1
    call parse_expr
    EB 0x48                             ; mov rdx,rax (arg3)
    EB 0x89
    EB 0xC2
    EB 0x5E                             ; pop rsi (arg2)
    EB 0x5F                             ; pop rdi (arg1)
    mov rax, TK_RPAREN
    call expect
    ret
.bi_argc:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov rax, TK_RPAREN
    call expect
    call .check_argv_target
    EB 0x8B                             ; mov eax,[data+8]  (argc)
    EB 0x04
    EB 0x25
    mov eax, DATA_VADDR+8
    call emit_dword
    call set_int_type
    ret
.bi_argv:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr                     ; index in generated rdi
    mov rax, TK_RPAREN
    call expect
    call .check_argv_target
    EB 0x48                             ; mov rdi,rax (index from parse_expr)
    EB 0x89
    EB 0xC7
    EB 0x48                             ; mov rax,[data+16] (argv)
    EB 0x8B
    EB 0x04
    EB 0x25
    mov eax, DATA_VADDR+16
    call emit_dword
    EB 0x48                             ; mov rcx,rdi
    EB 0x89
    EB 0xF9
    EB 0x48                             ; shl rcx,3
    EB 0xC1
    EB 0xE1
    EB 0x03
    EB 0x48                             ; add rax,rcx  (argv + index*8)
    EB 0x01
    EB 0xC8
    EB 0x48                             ; mov rax,[rax] (argv[index])
    EB 0x8B
    EB 0x00
    mov qword [r15+G_EXPR_TYPE], TY_PTR
    mov qword [r15+G_EXPR_AUX], TY_INT
    ret
.check_argv_target:
    cmp qword [r15+G_TARGET], TARGET_PE
    jne .argv_ok
    mov rbx, msg_pe_argv
    mov r12, msg_pe_argv.len
    call fatal
.argv_ok:
    ret
.bi_get8:
    call .parse_call_2
    EB 0x48                             ; mov rax,rdi
    EB 0x89
    EB 0xF8
    EB 0x48                             ; add rax,rsi
    EB 0x01
    EB 0xF0
    EB 0x0F                             ; movzx eax,byte [rax]
    EB 0xB6
    EB 0x00
    call set_int_type
    ret
.bi_put8:
    call .parse_call_3
    EB 0x48                             ; mov rax,rdi
    EB 0x89
    EB 0xF8
    EB 0x48                             ; add rax,rsi
    EB 0x01
    EB 0xF0
    EB 0x88                             ; mov [rax],dl
    EB 0x10
    EB 0x89                             ; mov eax,edx
    EB 0xD0
    call set_int_type
    ret
.bi_get32:
    call .parse_call_2
    EB 0x48                             ; mov rax,rdi
    EB 0x89
    EB 0xF8
    EB 0x48                             ; add rax,rsi
    EB 0x01
    EB 0xF0
    EB 0x8B                             ; mov eax,[rax]
    EB 0x00
    call set_int_type
    ret
.bi_put32:
    call .parse_call_3
    EB 0x48                             ; mov rax,rdi
    EB 0x89
    EB 0xF8
    EB 0x48                             ; add rax,rsi
    EB 0x01
    EB 0xF0
    EB 0x89                             ; mov [rax],edx
    EB 0x10
    EB 0x89                             ; mov eax,edx
    EB 0xD0
    call set_int_type
    ret
.bi_get64:
    call .parse_call_2
    EB 0x48                             ; mov rax,rdi
    EB 0x89
    EB 0xF8
    EB 0x48                             ; add rax,rsi
    EB 0x01
    EB 0xF0
    EB 0x48                             ; mov rax,[rax]
    EB 0x8B
    EB 0x00
    mov qword [r15+G_EXPR_TYPE], TY_PTR
    mov qword [r15+G_EXPR_AUX], TY_INT
    ret
.bi_put64:
    call .parse_call_3
    EB 0x48                             ; mov rax,rdi
    EB 0x89
    EB 0xF8
    EB 0x48                             ; add rax,rsi
    EB 0x01
    EB 0xF0
    EB 0x48                             ; mov [rax],rdx
    EB 0x89
    EB 0x10
    EB 0x89                             ; mov eax,edx
    EB 0xD0
    mov qword [r15+G_EXPR_TYPE], TY_PTR
    mov qword [r15+G_EXPR_AUX], TY_INT
    ret
.arena_alloc:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr                     ; byte count in generated eax
    mov rax, TK_RPAREN
    call expect
    EB 0x89                             ; mov edi,eax (byte count for alloc helper)
    EB 0xC7
    CALL_LABEL LBL_ALLOC
    mov qword [r15+G_EXPR_TYPE], TY_PTR
    mov qword [r15+G_EXPR_AUX], TY_INT
    ret
.arena_alloc_zero:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr
    mov rax, TK_RPAREN
    call expect
    EB 0x89                             ; mov edi,eax (byte count for alloc_zero helper)
    EB 0xC7
    CALL_LABEL LBL_ALLOC_ZERO
    mov qword [r15+G_EXPR_TYPE], TY_PTR
    mov qword [r15+G_EXPR_AUX], TY_INT
    ret
.sys_write:
    mov eax, 1
    call emit_syscall
    jmp .sys_done
.sys_read:
    mov eax, 0
    call emit_syscall
    jmp .sys_done
.sys_open:
    cmp qword [rsp], 2                  ; default mode = 0666 if omitted
    jne .sys_open_go
    EB 0xBA
    E4 0x1B6                            ; mov edx,0666
.sys_open_go:
    mov eax, 2
    call emit_syscall
    jmp .sys_done
.sys_close:
    mov eax, 3
    call emit_syscall
    jmp .sys_done
.sys_getpid:
    mov eax, 39
    call emit_syscall
    jmp .sys_done
.sys_time:
    EB 0x31
    EB 0xFF                             ; xor edi,edi -- time(NULL)
    mov eax, 201
    call emit_syscall
    jmp .sys_done
.sys_generic:
    call emit_syscall_generic
    jmp .sys_done
.sys_done:
    add rsp, 16
    call set_int_type
    ret
.pe_builtin_error:
    mov rbx, msg_pe_syscall
    mov r12, msg_pe_syscall.len
    call fatal
.too_many_args:
    mov rbx, msg_args
    mov r12, msg_args.len
    call fatal
.paren:
    call next_tok
    mov r12d, 1
    call parse_expr
    mov rax, TK_RPAREN
    call expect
    ret

alloc_slot:                             ; -> rax = next 8-byte stack displacement
    mov rax, [r15+G_SLOT_COUNT]
    cmp rax, 64
    jge .too_many
    inc rax
    inc qword [r15+G_SLOT_COUNT]
    neg rax
    shl rax, 3
    ret
.too_many:
    mov rbx, msg_too_many
    mov r12, msg_too_many.len
    call fatal

alloc_slots:                            ; rax=count -> rax = base displacement
    mov rcx, rax
    mov r8, [r15+G_SLOT_COUNT]
    add r8, rcx
    cmp r8, 64
    jg .too_many
    mov [r15+G_SLOT_COUNT], r8
    neg r8
    shl r8, 3
    mov rax, r8
    ret
.too_many:
    mov rbx, msg_too_many
    mov r12, msg_too_many.len
    call fatal

lookup_const:                           ; rax=hash -> rax=value pointer or -1
    xor rcx, rcx
.loop:
    cmp rcx, [r15+G_CONST_COUNT]
    jge .no
    lea rdx, [r15+ARENA_CONSTS]
    imul r8, rcx, 16
    add rdx, r8
    cmp [rdx], rax
    je .yes
    inc rcx
    jmp .loop
.yes:
    mov rax, rdx
    ret
.no:
    mov rax, -1
    ret

add_const:                              ; rbx=hash, eax=value
    mov rdx, [r15+G_CONST_COUNT]
    cmp rdx, 512
    jge .too_many
    lea r8, [r15+ARENA_CONSTS]
    imul r9, rdx, 16
    add r8, r9
    mov [r8], rbx
    mov [r8+8], rax
    inc qword [r15+G_CONST_COUNT]
    ret
.too_many:
    mov rbx, msg_const_limit
    mov r12, msg_const_limit.len
    call fatal

eval_expr:                              ; -> eax = compile-time integer
    call eval_term
.expr_loop:
    cmp qword [r13+TK_KIND], TK_PLUS
    je .plus
    cmp qword [r13+TK_KIND], TK_MINUS
    je .minus
    ret
.plus:
    push rax
    call next_tok
    call eval_term
    pop rcx
    add eax, ecx
    jmp .expr_loop
.minus:
    push rax
    call next_tok
    call eval_term
    pop rcx
    sub ecx, eax
    mov eax, ecx
    jmp .expr_loop

eval_term:
    call eval_factor
.term_loop:
    cmp qword [r13+TK_KIND], TK_STAR
    je .mul
    cmp qword [r13+TK_KIND], TK_SLASH
    je .div
    cmp qword [r13+TK_KIND], TK_PCT
    je .mod
    ret
.mul:
    push rax
    call next_tok
    call eval_factor
    pop rcx
    imul eax, ecx
    jmp .term_loop
.div:
    push rax
    call next_tok
    call eval_factor
    mov ecx, eax
    test ecx, ecx
    jz .divzero
    pop rax
    cdq
    idiv ecx
    jmp .term_loop
.mod:
    push rax
    call next_tok
    call eval_factor
    mov ecx, eax
    test ecx, ecx
    jz .divzero
    pop rax
    cdq
    idiv ecx
    mov eax, edx
    jmp .term_loop
.divzero:
    mov rbx, msg_const_div
    mov r12, msg_const_div.len
    call fatal

eval_factor:
    mov rax, [r13+TK_KIND]
    cmp rax, TK_INT
    je .int
    cmp rax, TK_TRUE
    je .one
    cmp rax, TK_FALSE
    je .zero
    cmp rax, TK_MINUS
    je .neg
    cmp rax, TK_PLUS
    je .pos
    cmp rax, TK_LPAREN
    je .paren
    cmp rax, TK_IDENT
    je .ident
    jmp .bad
.int:
    mov eax, [r13+TK_VAL]
    push rax
    call next_tok
    pop rax
    ret
.one:
    mov eax, 1
    push rax
    call next_tok
    pop rax
    ret
.zero:
    xor eax, eax
    push rax
    call next_tok
    pop rax
    ret
.neg:
    call next_tok
    call eval_factor
    neg eax
    ret
.pos:
    call next_tok
    call eval_factor
    ret
.paren:
    call next_tok
    call eval_expr
    push rax
    mov rax, TK_RPAREN
    call expect
    pop rax
    ret
.ident:
    mov rax, [r13+TK_VAL]
    call lookup_const
    cmp rax, -1
    je .bad
    mov eax, [rax+8]
    push rax
    call next_tok
    pop rax
    ret
.bad:
    mov rbx, msg_const_expr
    mov r12, msg_const_expr.len
    call fatal

parse_const:
    call next_tok                       ; consume 'const'
    cmp qword [r13+TK_KIND], TK_IDENT
    jne .bad_name
    mov rax, [r13+TK_VAL]
    mov [r15+G_CONST_HASH], rax
    call next_tok
    mov rax, TK_EQ
    call expect
    call eval_expr
    mov rbx, [r15+G_CONST_HASH]
    call add_const
    ret
.bad_name:
    mov rbx, msg_const_name
    mov r12, msg_const_name.len
    call fatal

lookup_entry:                           ; rax=hash -> rax = symbol record pointer or -1
    mov rcx, [r15+G_SYM_COUNT]
    dec rcx
.loop:
    cmp rcx, 0
    jl .no
    lea rdx, [r15+ARENA_SYMS]
    mov r8, rcx
    shl r8, 5
    add rdx, r8
    cmp [rdx], rax
    je .yes
    dec rcx
    jmp .loop
.yes:
    mov rax, rdx
    ret
.no:
    mov rax, -1
    ret

lookup:                                 ; rax=hash -> rax=offset or -1
    call lookup_entry
    cmp rax, -1
    je .no
    mov rax, [rax+8]
    ret
.no:
    mov rax, -1
    ret

add_sym:                                ; rax=hash, rcx=type, rdx=aux -> disp
    mov [r15+G_EXTRA_C], rax            ; hash
    mov [r15+G_EXTRA_D], rcx            ; type
    mov [r15+G_EXTRA_A], rdx            ; aux
    lea rdx, [r15+ARENA_SYMS]
    mov r8, [r15+G_SYM_COUNT]
    shl r8, 5
    add rdx, r8
    mov rax, [r15+G_EXTRA_C]
    mov [rdx], rax
    mov rax, [r15+G_EXTRA_D]
    mov [rdx+16], rax
    mov rax, [r15+G_EXTRA_A]
    mov [rdx+24], rax
    call alloc_slot
    mov r8, rax
    mov [rdx+8], r8
    inc qword [r15+G_SYM_COUNT]
    mov rax, r8
    ret

; ---- M7.3: runtime bounds checks --------------------------------------------
ensure_bounds_msg:                      ; append the trap message once, return its data offset in rax
    push rbx                            ; parse_assign keeps the target hash in rbx
    cmp qword [r15+G_BOUNDS_MSG], -1
    jne .done
    mov rax, [r15+G_DATA_LEN]
    mov [r15+G_BOUNDS_MSG], rax
    lea rbx, [bounds_msg]
    mov rcx, bounds_msg.len
.copy:
    test rcx, rcx
    jz .term
    mov al, [rbx]
    call emit_data_byte
    inc rbx
    dec rcx
    jmp .copy
.term:
    xor al, al
    call emit_data_byte
.done:
    pop rbx
    mov rax, [r15+G_BOUNDS_MSG]
    ret

trap_to_bounds:                         ; finish a near conditional jump (0F xx already emitted)
    E4 0
    mov rax, LBL_BOUNDS
    xor ecx, ecx
    call add_patch
    ret

emit_bounds_guard_imm:                  ; r10 = array length; generated eax = index
    push rbx                            ; parse_assign keeps its target hash here
    call ensure_bounds_msg
    mov rbx, r10                        ; reload length after the message helper
    EB 0x85                             ; test eax,eax
    EB 0xC0
    EB 0x0F                             ; js trap
    EB 0x88
    call trap_to_bounds
    EB 0x3D                             ; cmp eax, imm32 (length)
    mov eax, ebx
    call emit_dword
    EB 0x0F                             ; jae trap
    EB 0x83
    call trap_to_bounds
    pop rbx
    ret

emit_bounds_guard_mem:                  ; r10 = disp32 of slice length slot
    push rbx                            ; parse_assign keeps its target hash here
    call ensure_bounds_msg
    mov rbx, r10                        ; reload displacement after the message helper
    EB 0x85                             ; test eax,eax
    EB 0xC0
    EB 0x0F                             ; js trap
    EB 0x88
    call trap_to_bounds
    EB 0x3B                             ; cmp eax, [rbp+disp32]
    EB 0x85
    mov eax, ebx
    call emit_dword
    EB 0x0F                             ; jae trap
    EB 0x83
    call trap_to_bounds
    pop rbx
    ret

emit_bounds_routine:                    ; LBL_BOUNDS: print message, exit(3)
    call ensure_bounds_msg
    EB 0x55                             ; push rbp
    EB 0x48
    EB 0x89
    EB 0xE5                             ; mov rbp,rsp
    EB 0x48
    EB 0x83
    EB 0xEC
    EB 0x20                             ; sub rsp,32
    EB 0xBF                             ; mov edi,addr32
    mov rax, [r15+G_BOUNDS_MSG]
    add rax, [r15+G_DATA_VADDR]
    mov rcx, rax
    mov eax, ecx
    call emit_dword
    EB 0xBE                             ; mov esi,len32
    mov eax, bounds_msg.len
    call emit_dword
    CALL_LABEL LBL_PRINT_STR
    EB 0xB8                             ; mov eax,3
    E4 3
    call emit_process_exit
    EB 0xC9                             ; leave
    EB 0xC3                             ; ret
    ret

; ---------------------------------------------------------------------------
; print(int) routine emitted into generated code
; ---------------------------------------------------------------------------
emit_windows_write_call:                ; generated rsi=buffer, rdx=len -> WriteFile(stdout,...)
    EB 0x48
    EB 0x83
    EB 0xEC
    EB 0x30                             ; sub rsp,48 (shadow + one stack arg, 16-byte aligned)
    mov rax, PE_STDOUT_SLOT
    call emit_moffs_load_rcx            ; mov rcx,[stdout handle]
    EB 0x49
    EB 0x89
    EB 0xD0                             ; mov r8,rdx
    EB 0x48
    EB 0x89
    EB 0xF2                             ; mov rdx,rsi
    EB 0x45
    EB 0x31
    EB 0xC9                             ; xor r9d,r9d
    EB 0x48
    EB 0xC7
    EB 0x44
    EB 0x24
    EB 0x20
    EB 0
    EB 0
    EB 0
    EB 0
    EB 0
    EB 0
    EB 0
    EB 0
    mov rax, PE_IAT_WRITE
    call emit_call_iat
    EB 0x48
    EB 0x83
    EB 0xC4
    EB 0x30                             ; add rsp,48
    ret

init_pe_data:                           ; fill the PE import structures in the data image
    lea rdi, [r15+ARENA_DATA]
    xor eax, eax
    mov rcx, PE_HEAP
    rep stosb                           ; clear IAT, stdout slot, OFT, hints, descriptor

    lea rdi, [r15+ARENA_DATA+PE_HINT_GETSTD+2]
    lea rsi, [pe_name_getstd]
    mov rcx, pe_name_getstd.len
    call memcpy
    lea rdi, [r15+ARENA_DATA+PE_HINT_WRITE+2]
    lea rsi, [pe_name_write]
    mov rcx, pe_name_write.len
    call memcpy
    lea rdi, [r15+ARENA_DATA+PE_HINT_EXIT+2]
    lea rsi, [pe_name_exit]
    mov rcx, pe_name_exit.len
    call memcpy
    lea rdi, [r15+ARENA_DATA+PE_DLLNAME]
    lea rsi, [pe_dll_name]
    mov rcx, pe_dll_name.len
    call memcpy

    mov qword [r15+ARENA_DATA+PE_IAT_GETSTD], PE_RVA_DATA+PE_HINT_GETSTD
    mov qword [r15+ARENA_DATA+PE_IAT_WRITE],  PE_RVA_DATA+PE_HINT_WRITE
    mov qword [r15+ARENA_DATA+PE_IAT_EXIT],   PE_RVA_DATA+PE_HINT_EXIT
    mov qword [r15+ARENA_DATA+PE_OFT],        PE_RVA_DATA+PE_HINT_GETSTD
    mov qword [r15+ARENA_DATA+PE_OFT+8],      PE_RVA_DATA+PE_HINT_WRITE
    mov qword [r15+ARENA_DATA+PE_OFT+16],     PE_RVA_DATA+PE_HINT_EXIT

    mov dword [r15+ARENA_DATA+PE_IMPORT_DESC],      PE_RVA_DATA+PE_OFT
    mov dword [r15+ARENA_DATA+PE_IMPORT_DESC+16],   PE_RVA_DATA+PE_DLLNAME
    mov dword [r15+ARENA_DATA+PE_IMPORT_DESC+20],   PE_RVA_DATA+PE_IAT_GETSTD
    ret

emit_process_exit:                      ; generated eax = exit code
    cmp qword [r15+G_TARGET], TARGET_PE
    je .pe
    EB 0x89
    EB 0xC7                             ; mov edi,eax
    EB 0xB8
    E4 60
    EB 0x0F
    EB 0x05                             ; syscall
    ret
.pe:
    EB 0x48
    EB 0x83
    EB 0xEC
    EB 0x20                             ; sub rsp,32 (shadow space)
    EB 0x89
    EB 0xC1                             ; mov ecx,eax
    mov rax, PE_IAT_EXIT
    call emit_call_iat
    EB 0x48
    EB 0x83
    EB 0xC4
    EB 0x20                             ; add rsp,32
    ret

emit_pe_entry:                          ; obtain stdout handle, call main, ExitProcess
    EB 0x48
    EB 0x83
    EB 0xEC
    EB 0x28                             ; sub rsp,40
    EB 0xB9
    E4 0xFFFFFFF5                       ; mov ecx,STD_OUTPUT_HANDLE (-11)
    mov rax, PE_IAT_GETSTD
    call emit_call_iat
    mov rax, PE_STDOUT_SLOT
    call emit_moffs_store_rax
    EB 0x48
    EB 0x83
    EB 0xC4
    EB 0x28                             ; add rsp,40
    EB 0xE8
    E4 0
    mov rax, LBL_MAIN
    xor rcx, rcx
    call add_patch
    EB 0x48
    EB 0x83
    EB 0xEC
    EB 0x08                             ; align the post-main stack for ExitProcess
    call emit_process_exit
    ret

emit_print_routine:
    EB 0x55                             ; push rbp
    EB 0x48
    EB 0x89
    EB 0xE5                             ; mov rbp,rsp
    EB 0x48
    EB 0x83
    EB 0xEC
    EB 0x40                             ; sub rsp,64
    EB 0x49
    EB 0x89
    EB 0xF8                             ; mov r8,rdi
    EB 0x48
    EB 0x8D
    EB 0x75
    EB 0xE0                             ; lea rsi,[rbp-32]
    EB 0xC6
    EB 0x46
    EB 0x1F
    EB 0x0A                             ; mov byte [rsi+31],10 ('\n')
    EB 0x4C
    EB 0x8D
    EB 0x4E
    EB 0x1E                             ; lea r9,[rsi+30]
    EB 0x45
    EB 0x31
    EB 0xD2                             ; xor r10d,r10d (digit count)
    EB 0x45
    EB 0x31
    EB 0xDB                             ; xor r11d,r11d (sign flag = 0)
    EB 0x4D
    EB 0x85
    EB 0xC0                             ; test r8,r8
    JCC_LABEL 0x89, LBL_SIGN_DONE       ; jns sign_done
    EB 0x41
    EB 0xB3
    EB 0x01                             ; mov r11b,1
    EB 0x49
    EB 0xF7
    EB 0xD8                             ; neg r8
    mov rax, LBL_SIGN_DONE
    call set_label
    EB 0x4D
    EB 0x85
    EB 0xC0                             ; test r8,r8
    JCC_LABEL 0x85, LBL_LOOP            ; jnz loop
    EB 0x41
    EB 0xC6
    EB 0x01
    EB 0x30                             ; mov byte [r9],'0'
    EB 0x49
    EB 0xFF
    EB 0xC9                             ; dec r9
    EB 0x41
    EB 0xFF
    EB 0xC2                             ; inc r10d
    JMP_LABEL LBL_DONE
    mov rax, LBL_LOOP
    call set_label
    EB 0x4D
    EB 0x85
    EB 0xC0                             ; test r8,r8
    JCC_LABEL 0x84, LBL_DONE            ; je done
    EB 0x4C                             ; mov rax,r8
    EB 0x89
    EB 0xC0
    EB 0x48                             ; xor rdx,rdx
    EB 0x31
    EB 0xD2
    EB 0x48                             ; mov rcx,10
    EB 0xC7
    EB 0xC1
    E4 10
    EB 0x48                             ; div rcx
    EB 0xF7
    EB 0xF1
    EB 0x49                             ; mov r8,rax
    EB 0x89
    EB 0xC0
    EB 0x80
    EB 0xC2
    EB 0x30                             ; add dl,48
    EB 0x41
    EB 0x88
    EB 0x11                             ; mov [r9],dl
    EB 0x49
    EB 0xFF
    EB 0xC9                             ; dec r9
    EB 0x41
    EB 0xFF
    EB 0xC2                             ; inc r10d
    JMP_LABEL LBL_LOOP
    mov rax, LBL_DONE
    call set_label
    EB 0x45
    EB 0x84
    EB 0xDB                             ; test r11b,r11b
    JCC_LABEL 0x84, LBL_NOSIGN          ; je no_sign
    EB 0x41
    EB 0xC6
    EB 0x01
    EB 0x2D                             ; mov byte [r9],'-'
    EB 0x41
    EB 0xFF
    EB 0xC2                             ; inc r10d
    JMP_LABEL LBL_WRITE                 ; r9 already points at '-'
    mov rax, LBL_NOSIGN
    call set_label
    EB 0x49
    EB 0xFF
    EB 0xC1                             ; inc r9 (back to first digit)
    mov rax, LBL_WRITE
    call set_label
    EB 0x4C
    EB 0x89
    EB 0xCE                             ; mov rsi,r9
    EB 0x4C
    EB 0x89
    EB 0xD2                             ; mov rdx,r10
    EB 0x48
    EB 0x83
    EB 0xC2
    EB 0x01                             ; add rdx,1 (include '\n')
    cmp qword [r15+G_TARGET], TARGET_PE
    je .int_pe_write
    EB 0xBF
    E4 1                                ; mov edi,1
    EB 0xB8
    E4 1                                ; mov eax,1 (sys_write)
    EB 0x0F
    EB 0x05                             ; syscall
    EB 0xC9                             ; leave
    EB 0xC3                             ; ret
    ret
.int_pe_write:
    call emit_windows_write_call
    EB 0xC9                             ; leave
    EB 0xC3                             ; ret
    ret

; ---------------------------------------------------------------------------
; print(str) routine: rdi=pointer, esi=length, raw write + newline
; ---------------------------------------------------------------------------
emit_print_str_routine:
    EB 0x55                             ; push rbp
    EB 0x48
    EB 0x89
    EB 0xE5                             ; mov rbp,rsp
    EB 0x48
    EB 0x83
    EB 0xEC
    EB 0x20                             ; sub rsp,32
    EB 0x48
    EB 0x89
    EB 0x7D
    EB 0xF8                             ; mov [rbp-8],rdi
    EB 0x48
    EB 0x89
    EB 0x75
    EB 0xF0                             ; mov [rbp-16],rsi
    EB 0xC6
    EB 0x45
    EB 0xE8
    EB 0x0A                             ; mov byte [rbp-24],10
    EB 0x48
    EB 0x8B
    EB 0x75
    EB 0xF8                             ; mov rsi,[rbp-8]
    EB 0x48
    EB 0x8B
    EB 0x55
    EB 0xF0                             ; mov rdx,[rbp-16]
    cmp qword [r15+G_TARGET], TARGET_PE
    je .str_pe_write
    EB 0xBF
    E4 1                                ; mov edi,1
    EB 0xB8
    E4 1                                ; mov eax,1 (sys_write)
    EB 0x0F
    EB 0x05                             ; syscall
    EB 0x48
    EB 0x8D
    EB 0x75
    EB 0xE8                             ; lea rsi,[rbp-24]
    EB 0xBA
    E4 1                                ; mov edx,1
    EB 0xBF
    E4 1                                ; mov edi,1
    EB 0xB8
    E4 1                                ; mov eax,1
    EB 0x0F
    EB 0x05                             ; syscall
    EB 0xC9                             ; leave
    EB 0xC3                             ; ret
    ret
.str_pe_write:
    call emit_windows_write_call        ; the string
    EB 0x48
    EB 0x8D
    EB 0x75
    EB 0xE8                             ; lea rsi,[rbp-24]
    EB 0xBA
    E4 1                                ; mov edx,1
    call emit_windows_write_call        ; the newline
    EB 0xC9                             ; leave
    EB 0xC3                             ; ret
    ret

emit_alloc_routine:
    ; in: edi = byte count. out: rax = old bump pointer.
    ; The first 8 bytes of the data segment hold the next free address.
    call emit_heap_load                  ; mov rax,[heap]
    EB 0x48
    EB 0x89
    EB 0xC1                             ; mov rcx,rax (old pointer)
    EB 0x48
    EB 0x89
    EB 0xC2                             ; mov rdx,rax
    EB 0x48
    EB 0x01
    EB 0xFA                             ; add rdx,rdi
    EB 0x48
    EB 0x83
    EB 0xC2
    EB 0x07                             ; add rdx,7
    EB 0x48
    EB 0x83
    EB 0xE2
    EB 0xF8                             ; and rdx,-8
    EB 0x48
    EB 0x89
    EB 0xD0                             ; mov rax,rdx
    call emit_heap_store                 ; mov [heap],rax
    EB 0x48
    EB 0x89
    EB 0xC8                             ; mov rax,rcx (return old pointer)
    EB 0xC3                             ; ret
    ret

emit_alloc_zero_routine:
    ; in: edi = byte count. out: rax = zeroed block pointer.
    EB 0x48
    EB 0x89
    EB 0xFE                             ; mov rsi,rdi (length)
    call emit_heap_load                  ; rax = old pointer
    EB 0x49
    EB 0x89
    EB 0xC1                             ; mov r9,rax
    EB 0x48
    EB 0x89
    EB 0xC2                             ; mov rdx,rax
    EB 0x48
    EB 0x01
    EB 0xF2                             ; add rdx,rsi
    EB 0x48
    EB 0x83
    EB 0xC2
    EB 0x07
    EB 0x48
    EB 0x83
    EB 0xE2
    EB 0xF8
    EB 0x48
    EB 0x89
    EB 0xD0                             ; mov rax,rdx
    call emit_heap_store                 ; store new bump pointer
    EB 0x4C
    EB 0x89
    EB 0xCF                             ; mov rdi,r9
    EB 0x48
    EB 0x89
    EB 0xF1                             ; mov rcx,rsi
    EB 0x31
    EB 0xC0                             ; xor eax,eax
    EB 0xF3
    EB 0xAA                             ; rep stosb
    EB 0x4C
    EB 0x89
    EB 0xC8                             ; mov rax,r9
    EB 0xC3                             ; ret
    ret

; ===========================================================================
; ELF WRITER (for the program generated from .zx)
; ===========================================================================
write_zeros:                            ; edi=fd, rcx=byte count -- write zeros from zero_page
    ; IMPORTANT: the syscall instruction destroys rcx (and r11) on real
    ; x86-64 hardware. Keep the remaining count in r8, which syscall preserves.
    push r8
    mov r8, rcx
.loop:
    test r8, r8
    jz .done
    mov r14, 4096
    cmp r8, r14
    jae .go
    mov r14, r8
.go:
    mov edx, r14d
    lea rsi, [zero_page]
    mov eax, 1
    syscall
    cmp rax, -4095
    ja .write_failed
    sub r8, r14
    jmp .loop
.done:
    pop r8
    ret
.write_failed:
    pop r8
    lea rbx, [msg_write_zero]
    mov r12, msg_write_zero.len
    jmp fatal

write_pe_output:
    ; finalise the bump-pointer stored at the start of the PE data section
    mov rax, [r15+G_DATA_LEN]
    add rax, 15
    and rax, ~15
    add rax, [r15+G_DATA_VADDR]
    mov [r15+ARENA_DATA+PE_HEAP], rax

    ; clear the 512-byte header buffer
    lea rdi, [r15+ARENA_ELF]
    xor eax, eax
    mov rcx, 0x200
    rep stosb

    mov word [r15+ARENA_ELF+0x0], 23117
    mov dword [r15+ARENA_ELF+0x3c], 128
    mov dword [r15+ARENA_ELF+0x80], 17744
    mov word [r15+ARENA_ELF+0x84], 34404
    mov word [r15+ARENA_ELF+0x86], 2
    mov dword [r15+ARENA_ELF+0x88], 0
    mov dword [r15+ARENA_ELF+0x8c], 0
    mov dword [r15+ARENA_ELF+0x90], 0
    mov word [r15+ARENA_ELF+0x94], 240
    mov word [r15+ARENA_ELF+0x96], 34
    mov word [r15+ARENA_ELF+0x98], 523
    mov dword [r15+ARENA_ELF+0xa8], 4096
    mov dword [r15+ARENA_ELF+0xac], 4096
    mov qword [r15+ARENA_ELF+0xb0], 4194304
    mov dword [r15+ARENA_ELF+0xb8], 4096
    mov dword [r15+ARENA_ELF+0xbc], 512
    mov word [r15+ARENA_ELF+0xc0], 6
    mov word [r15+ARENA_ELF+0xc2], 0
    mov word [r15+ARENA_ELF+0xc4], 0
    mov word [r15+ARENA_ELF+0xc6], 0
    mov word [r15+ARENA_ELF+0xc8], 6
    mov word [r15+ARENA_ELF+0xca], 0
    mov dword [r15+ARENA_ELF+0xcc], 0
    mov dword [r15+ARENA_ELF+0xd0], 73728
    mov dword [r15+ARENA_ELF+0xd4], 512
    mov dword [r15+ARENA_ELF+0xd8], 0
    mov word [r15+ARENA_ELF+0xdc], 3
    mov word [r15+ARENA_ELF+0xde], 33056                ; 0x8120: no DYNAMIC_BASE (fixed 0x400000)
    mov qword [r15+ARENA_ELF+0xe0], 1048576
    mov qword [r15+ARENA_ELF+0xe8], 4096
    mov qword [r15+ARENA_ELF+0xf0], 1048576
    mov qword [r15+ARENA_ELF+0xf8], 4096
    mov dword [r15+ARENA_ELF+0x100], 0
    mov dword [r15+ARENA_ELF+0x104], 16
    mov dword [r15+ARENA_ELF+0x110], 8320
    mov dword [r15+ARENA_ELF+0x114], 40
    mov dword [r15+ARENA_ELF+0x194], 4096
    mov dword [r15+ARENA_ELF+0x1ac], 1610612768
    mov dword [r15+ARENA_ELF+0x1bc], 8192
    mov dword [r15+ARENA_ELF+0x1d4], 1073741888

    lea rdi, [r15+ARENA_ELF+0x188]
    lea rsi, [pe_sec_text]
    mov rcx, 8
    call memcpy
    lea rdi, [r15+ARENA_ELF+0x1B0]
    lea rsi, [pe_sec_rdata]
    mov rcx, 8
    call memcpy

    ; size-dependent fields
    mov rbx, [r15+G_CODE_LEN]
    lea rax, [rbx+0x1ff]
    and rax, ~0x1ff
    mov r8, rax                         ; aligned .text raw size
    mov r9, r8
    sub r9, rbx                         ; .text padding
    mov r10, [r15+G_DATA_LEN]
    lea rax, [r10+0x1ff]
    and rax, ~0x1ff
    mov r11, rax                        ; aligned .rdata raw size
    mov r12, r11
    sub r12, r10                        ; .rdata padding

    mov dword [r15+ARENA_ELF+0x9c], r8d
    mov dword [r15+ARENA_ELF+0xa0], r11d
    mov dword [r15+ARENA_ELF+0x188+8], ebx
    mov dword [r15+ARENA_ELF+0x188+16], r8d
    mov dword [r15+ARENA_ELF+0x188+20], 0x200
    mov dword [r15+ARENA_ELF+0x1B0+8], r10d
    mov dword [r15+ARENA_ELF+0x1B0+16], r11d
    lea rax, [r8+0x200]
    mov dword [r15+ARENA_ELF+0x1B0+20], eax

    mov rdi, [r15+G_OUT]
    mov esi, 577                        ; O_WRONLY|O_CREAT|O_TRUNC
    mov edx, 0x1B6                      ; 0666
    mov eax, 2
    syscall
    cmp rax, -4095
    ja pe_write_open_failed
    mov r13, rax

    mov edi, r13d
    lea rsi, [r15+ARENA_ELF]
    mov edx, 0x200
    mov eax, 1
    syscall

    mov edi, r13d
    lea rsi, [r15+ARENA_CODE]
    mov edx, ebx
    mov eax, 1
    syscall
    mov rcx, r9
    call write_zeros

    mov edi, r13d
    lea rsi, [r15+ARENA_DATA]
    mov edx, r10d
    mov eax, 1
    syscall
    mov rcx, r12
    call write_zeros

    mov edi, r13d
    mov eax, 3
    syscall
    ret

pe_write_open_failed:
    lea rbx, [msg_write]
    mov r12, msg_write.len
    jmp fatal

write_output:
    cmp qword [r15+G_TARGET], TARGET_PE
    je write_pe_output
    jmp write_elf_output

write_elf_output:
    ; ---- finalise the data image: [0..7] is the bump-heap pointer ----------
    mov rax, [r15+G_DATA_LEN]
    add rax, 15
    and rax, ~15
    add rax, DATA_VADDR
    lea rsi, [r15+ARENA_DATA]
    mov [rsi], rax

    ; ---- ELF header --------------------------------------------------------
    lea rdi, [r15+ARENA_ELF]
    lea rsi, [elf_ident]
    mov rcx, 16
    call memcpy
    lea rdi, [r15+ARENA_ELF+16]
    mov word [rdi], 2
    mov word [rdi+2], 0x3E
    mov dword [rdi+4], 1
    mov qword [rdi+8], 0x4000B0         ; e_entry
    mov qword [rdi+16], 0x40            ; e_phoff
    mov qword [rdi+24], 0
    mov dword [rdi+32], 0
    mov word [rdi+36], 64
    mov word [rdi+38], 56
    mov word [rdi+40], 2                ; two PT_LOAD segments
    mov word [rdi+42], 64
    mov word [rdi+44], 0
    mov word [rdi+46], 0

    ; ---- PT_LOAD #1 : RX code ---------------------------------------------
    lea rdi, [r15+ARENA_ELF+64]
    mov dword [rdi], 1
    mov dword [rdi+4], 5
    mov qword [rdi+8], 0
    mov qword [rdi+16], 0x400000
    mov qword [rdi+24], 0x400000
    mov rax, [r15+G_CODE_LEN]
    add rax, 0xB0
    mov [rdi+32], rax
    mov [rdi+40], rax
    mov qword [rdi+48], 0x1000

    ; ---- PT_LOAD #2 : RW static data + 8 MiB zero-filled heap --------------
    lea rdi, [r15+ARENA_ELF+120]
    mov dword [rdi], 1
    mov dword [rdi+4], 6
    mov rax, [r15+G_CODE_LEN]
    add rax, 0xB0
    mov rdx, rax
    and rdx, 0xFFF
    jz .aligned
    mov rdx, 0x1000
    sub rdx, rax
    and rdx, 0xFFF
    add rax, rdx                        ; rax = page-aligned data file offset
.aligned:
    mov [r15+G_EXTRA_A], rax            ; keep offset for write padding
    mov [rdi+8], rax
    mov qword [rdi+16], DATA_VADDR
    mov qword [rdi+24], DATA_VADDR
    mov rdx, [r15+G_DATA_LEN]
    mov [rdi+32], rdx
    mov qword [rdi+40], 0x800000
    mov qword [rdi+48], 0x1000

    ; ---- open output file --------------------------------------------------
    mov rdi, [r15+G_OUT]
    mov esi, 0x241
    mov edx, 0x1ED
    mov eax, 2
    syscall
    cmp rax, -4095
    ja write_open_failed
    mov r14, rax

    ; 176 bytes: ELF header + two program headers
    mov rdi, r14
    lea rsi, [r15+ARENA_ELF]
    mov rdx, 176
    mov eax, 1
    syscall

    mov rdi, r14
    lea rsi, [r15+ARENA_CODE]
    mov rdx, [r15+G_CODE_LEN]
    mov eax, 1
    syscall

    ; zero padding up to the page-aligned data offset
    mov rdx, [r15+G_EXTRA_A]
    sub rdx, [r15+G_CODE_LEN]
    sub rdx, 0xB0
    test rdx, rdx
    jz .write_data
    mov rdi, r14
    lea rsi, [zero_page]
    mov eax, 1
    syscall
.write_data:
    mov rdi, r14
    lea rsi, [r15+ARENA_DATA]
    mov rdx, [r15+G_DATA_LEN]
    mov eax, 1
    syscall

    mov rdi, r14
    mov eax, 3
    syscall
    ret

memcpy:                                 ; rdi=dst rsi=src rcx=len
.loop:
    test rcx, rcx
    jz .done
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jmp .loop
.done:
    ret

strcmp:                                 ; rdi,rsi -> rax=0 if equal
.loop:
    mov al, [rdi]
    mov dl, [rsi]
    cmp al, dl
    jne .no
    test al, al
    jz .yes
    inc rdi
    inc rsi
    jmp .loop
.yes:
    xor rax, rax
    ret
.no:
    mov rax, 1
    ret

; ---------------------------------------------------------------------------
; Diagnostics (minimal in M1, full colour engine arrives in Milestone 4)
; ---------------------------------------------------------------------------
puts:                                   ; rsi=ptr rdx=len
    mov edi, 1
    mov eax, 1
    syscall
    ret

putnum:                                 ; rax=u64 -> decimal
    sub rsp, 32
    mov r8, rax
    lea r9, [rsp+32]
    test r8, r8
    jnz .loopstart
    dec r9
    mov byte [r9], '0'
    jmp .write
.loopstart:
    mov rcx, 10
.loop:
    xor rdx, rdx
    mov rax, r8
    div rcx
    mov r8, rax
    add dl, '0'
    dec r9
    mov [r9], dl
    test r8, r8
    jnz .loop
.write:
    mov rsi, r9
    lea rdx, [rsp+32]
    sub rdx, r9
    call puts
    add rsp, 32
    ret

diag_sync_pos:
    mov rcx, [r15+G_ERR_TOK]
    test rcx, rcx
    jz .keep
    cmp qword [r15+G_SRC_LEN], 0
    je .keep
    mov eax, [rcx+TK_LINE]
    mov [r15+G_LINE], rax
    mov eax, [rcx+TK_COL]
    mov [r15+G_COL], rax
    mov eax, [rcx+TK_OFF]
    mov [r15+G_OFF], rax
    mov eax, [rcx+TK_LEN]
    test eax, eax
    jnz .have_len
    mov eax, 1
.have_len:
    mov [r15+G_ERR_LEN], rax
    ret
.keep:
    cmp qword [r15+G_ERR_LEN], 0
    jne .have
    mov qword [r15+G_ERR_LEN], 1
.have:
    ret

diag_caret:
    cmp qword [r15+G_SRC_LEN], 0
    je .ret
    mov r10, [r15+G_OFF]
    cmp r10, [r15+G_SRC_LEN]
    jae .ret
    lea rbx, [r15+ARENA_SOURCE]         ; rbx = source base (fatal restores it)
    mov r8, r10                         ; walk back to line start
.ls_back:
    test r8, r8
    jz .have_start
    dec r8
    cmp byte [rbx+r8], 10
    jne .ls_back
    inc r8
.have_start:
    mov r9, r10                         ; walk forward to line end
.ls_fwd:
    cmp r9, [r15+G_SRC_LEN]
    jae .have_end
    cmp byte [rbx+r9], 10
    je .have_end
    inc r9
    jmp .ls_fwd
.have_end:
    mov rsi, msg_src_head
    mov rdx, msg_src_head.len
    call puts
    mov rsi, rbx
    add rsi, r8
    mov rdx, r10
    sub rdx, r8
    call puts
    mov rsi, msg_yellow
    mov rdx, msg_yellow.len
    call puts
    mov rax, [r15+G_ERR_LEN]
    mov rcx, r9
    sub rcx, r10
    cmp rax, rcx
    jbe .len_ok
    mov rax, rcx
.len_ok:
    test rax, rax
    jnz .nonzero
    mov rax, 1
.nonzero:
    mov [r15+G_TMP], rax                ; colored length, kept across puts
    mov rsi, rbx
    add rsi, r10
    mov rdx, rax
    call puts
    mov rsi, msg_reset
    mov rdx, msg_reset.len
    call puts
    mov rax, [r15+G_TMP]
    mov rcx, r10
    add rcx, rax
    mov rsi, rbx
    add rsi, rcx
    mov rdx, r9
    sub rdx, rcx
    call puts
    mov rsi, msg_nl
    mov rdx, 1
    call puts
    mov rsi, msg_caret_head
    mov rdx, msg_caret_head.len
    call puts
    mov rax, [r15+G_COL]
    test rax, rax
    jbe .spaces_done
    dec rax
.sp_loop:
    test rax, rax
    jz .spaces_done
    mov rsi, msg_space
    mov rdx, 1
    call puts
    dec rax
    jmp .sp_loop
.spaces_done:
    mov rsi, msg_yellow
    mov rdx, msg_yellow.len
    call puts
    mov rax, [r15+G_ERR_LEN]
    test rax, rax
    jnz .carets_ok
    mov rax, 1
.carets_ok:
.caret_loop:
    test rax, rax
    jz .carets_done
    mov rsi, msg_caret
    mov rdx, 1
    call puts
    dec rax
    jmp .caret_loop
.carets_done:
    mov rsi, msg_reset
    mov rdx, msg_reset.len
    call puts
    mov rsi, msg_nl
    mov rdx, 1
    call puts
.ret:
    ret

fatal:                                  ; rbx=message ptr, r12=message len
    push rbx
    push r12
    call diag_sync_pos
    mov rsi, msg_red
    mov rdx, msg_red.len
    call puts
    mov rsi, msg_prefix
    mov rdx, msg_prefix.len
    call puts
    mov rax, [r15+G_LINE]
    call putnum
    mov rsi, msg_colon
    mov rdx, msg_colon.len
    call puts
    mov rax, [r15+G_COL]
    call putnum
    mov rsi, msg_space
    mov rdx, msg_space.len
    call puts
    mov rsi, rbx
    mov rdx, r12
    call puts
    mov rsi, msg_nl
    mov rdx, 1
    call puts
    call diag_caret
    mov rsi, msg_reset
    mov rdx, msg_reset.len
    call puts
    pop r12
    pop rbx
    mov edi, 1
    mov eax, 60
    syscall

die_bare:                               ; rsi=message ptr, rdx=len; no globals
    mov edi, 1
    mov eax, 1
    syscall
    mov edi, 1
    mov eax, 60
    syscall

usage_error:
    mov rbx, msg_usage
    mov r12, msg_usage.len
    call fatal
mmap_failed:
    mov rsi, msg_mmap
    mov rdx, msg_mmap.len
    jmp die_bare
open_failed:
    mov rbx, msg_open
    mov r12, msg_open.len
    call fatal
read_failed:
    mov rbx, msg_read
    mov r12, msg_read.len
    call fatal
write_open_failed:
    mov rbx, msg_write
    mov r12, msg_write.len
    call fatal

; ===========================================================================
; STATIC DATA
; ===========================================================================
elf_ident:
    db 0x7F, 'E', 'L', 'F', 2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0

fnv_basis:      dq 0xCBF29CE484222325
fnv_prime:      dq 0x100000001B3
hash_let:       dq HASH_LET
hash_print:     dq HASH_PRINT
hash_exit:      dq HASH_EXIT
hash_fn:        dq HASH_FN
hash_return:    dq HASH_RETURN
hash_true:      dq HASH_TRUE
hash_false:     dq HASH_FALSE
hash_if:        dq HASH_IF
hash_else:      dq HASH_ELSE
hash_while:     dq HASH_WHILE
hash_for:       dq HASH_FOR
hash_struct:    dq HASH_STRUCT
hash_len:       dq HASH_LEN
hash_const:     dq HASH_CONST
hash_null:      dq HASH_NULL
hash_match:     dq HASH_MATCH

hash_ok:        dq 0x091d5d07b5b33dcf
hash_err:       dq 0xd90625198e16ea2c
hash_is_ok:     dq 0x27375ef9f7c6c018
hash_is_err:    dq 0xc0a168c037edccc1
hash_unwrap:    dq 0x5c4e7260c8aacb9e
hash_unwrap_err:dq 0xceee8904521ffba6
hash_alloc:     dq 0x69cf93bb73bb6a16
hash_alloc_zero:dq 0xe92a03730b930a7d
hash_result:    dq 0x890e983a7be64da4
hash_write:     dq HASH_WRITE
hash_read:      dq HASH_READ
hash_open:      dq HASH_OPEN
hash_close:     dq HASH_CLOSE
hash_getpid:    dq HASH_GETPID
hash_time:      dq HASH_TIME
hash_syscall:   dq HASH_SYSCALL
hash_argc:      dq 0x894920843ebc824c
hash_argv:      dq 0x89492d843ebc9863
hash_get8:      dq 0x67283271efacfabd
hash_put8:      dq 0x6c75510e2758c2a2
hash_get32:     dq 0xf623449a42cea15a
hash_put32:     dq 0xa433550cdbe73d8f
hash_get64:     dq 0xf618b49a42c55825
hash_put64:     dq 0xa4225d0cdbd8d7f4

default_out:    db "a.out", 0
dash_o:         db "-o", 0
dash_t:         db "-t", 0
target_elf:     db "elf", 0
target_pe:      db "pe", 0

pe_name_getstd: db "GetStdHandle", 0
.len           equ $ - pe_name_getstd
pe_name_write:  db "WriteFile", 0
.len           equ $ - pe_name_write
pe_name_exit:   db "ExitProcess", 0
.len           equ $ - pe_name_exit
pe_dll_name:    db "KERNEL32.DLL", 0
.len           equ $ - pe_dll_name
pe_sec_text:    db ".text", 0, 0, 0
pe_sec_rdata:   db ".rdata", 0, 0

msg_prefix:     db "zvux0: error at line "
.len           equ $ - msg_prefix
msg_colon:      db ":"
.len           equ $ - msg_colon
msg_space:      db " "
.len           equ $ - msg_space
msg_nl:         db 10
.len           equ $ - msg_nl
msg_red:        db 0x1B, '[1;31m'
.len           equ $ - msg_red
msg_yellow:     db 0x1B, '[1;33m'
.len           equ $ - msg_yellow
msg_reset:      db 0x1B, '[0m'
.len           equ $ - msg_reset
msg_caret:      db "^"
.len           equ $ - msg_caret
msg_src_head:   db 10, "  | "
.len           equ $ - msg_src_head
msg_caret_head: db "  | "
.len           equ $ - msg_caret_head
msg_usage:      db "usage: zvux0 input.zx [-o output] [-t elf|pe]"
.len           equ $ - msg_usage
msg_mmap:       db "cannot allocate memory"
.len           equ $ - msg_mmap
msg_open:       db "cannot open input file"
.len           equ $ - msg_open
msg_read:       db "cannot read input file"
.len           equ $ - msg_read
msg_write:      db "cannot create output file"
.len           equ $ - msg_write
msg_write_zero: db "write failed while padding output"
.len           equ $ - msg_write_zero
msg_badchar:    db "unknown character"
.len           equ $ - msg_badchar
msg_statement:  db "expected: let | print | exit | return | if | while | for | fn"
.len           equ $ - msg_statement
msg_rbrace:     db "expected '}'"
.len           equ $ - msg_rbrace
msg_return:     db "return outside fn"
.len           equ $ - msg_return
msg_unknown_fn: db "unknown function"
.len           equ $ - msg_unknown_fn
msg_args:       db "too many arguments (max 6)"
.len           equ $ - msg_args
msg_badfn:      db "invalid fn declaration or too many functions"
.len           equ $ - msg_badfn
msg_badstruct:  db "invalid struct declaration or too many structs/fields"
.len           equ $ - msg_badstruct
msg_ident:      db "expected identifier after let"
.len           equ $ - msg_ident
msg_expr:       db "expected expression"
.len           equ $ - msg_expr
msg_expected:   db "unexpected token"
.len           equ $ - msg_expected
msg_unknown_var: db "unknown variable"
.len           equ $ - msg_unknown_var
msg_too_many:   db "too many variables (limit: 64)"
.len           equ $ - msg_too_many
msg_too_many_fn: db "too many functions (limit: 112)"
.len             equ $ - msg_too_many_fn
msg_target:     db "unknown target (use elf or pe)"
.len           equ $ - msg_target
msg_pe_syscall: db "syscall stdlib is Linux-only; rebuild with -t elf"
.len           equ $ - msg_pe_syscall
msg_pe_argv:    db "argv stdlib is Linux-only; rebuild with -t elf"
.len           equ $ - msg_pe_argv
msg_unknown:    db "unknown token"
.len           equ $ - msg_unknown
msg_const_name: db "expected identifier after const"
.len           equ $ - msg_const_name
msg_const_expr: db "expected compile-time integer expression"
.len           equ $ - msg_const_expr
msg_const_div:  db "division by zero in const expression"
.len           equ $ - msg_const_div
msg_const_limit: db "too many constants (limit: 512)"
.len           equ $ - msg_const_limit
msg_bad_result: db "expected Result[T, E] type annotation"
.len           equ $ - msg_bad_result
msg_result_expr: db "expected a Result value"
.len           equ $ - msg_result_expr
msg_match_result: db "match requires a Result value"
.len           equ $ - msg_match_result
msg_match_arm: db "expected Ok(name) or Err(name) arm"
.len           equ $ - msg_match_arm
bounds_msg:    db "index out of bounds"
.len           equ $ - bounds_msg
msg_badnum:    db "invalid digit in numeric literal (use 0-9, 0x hex, 0b binary)"
.len           equ $ - msg_badnum

align 4096
zero_page:      times 4096 db 0

file_end:
