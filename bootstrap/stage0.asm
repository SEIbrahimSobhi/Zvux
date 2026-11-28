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
ORG 0x400000

; ---------------------------------------------------------------------------
; ELF64 header (64 bytes) + one program header (56 bytes)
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
    dq _start                   ; e_entry    = 0x400078
    dq phdr - $$                ; e_phoff    = 0x40
    dq 0                        ; e_shoff    = none
    dd 0                        ; e_flags
    dw 64                       ; e_ehsize
    dw 56                       ; e_phentsize
    dw 1                        ; e_phnum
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
    dq file_end - $$            ; p_memsz  (no .bss in M1)
    dq 0x1000                   ; p_align

; ---------------------------------------------------------------------------
; Arena layout (allocated once with mmap syscall 9)
; ---------------------------------------------------------------------------
%define ARENA_SOURCE   0x00000000      ; 1 MiB source text
%define ARENA_TOKENS   0x00100000      ; 1 MiB = 32768 tokens * 32 bytes
%define ARENA_SYMS     0x00200000      ; 128 KiB = 4096 symbols * 32 bytes
%define ARENA_FUNCS    0x00220000      ; 16 KiB = 512 function records * 32 bytes
%define ARENA_CODE     0x00300000      ; 2 MiB emitted x86-64 bytes
%define ARENA_PATCHES  0x00500000      ; 384 KiB = 16384 patches * 24 bytes
%define ARENA_ELF      0x00560000      ; 256 bytes output ELF header+phdr
%define ARENA_GLOBALS  0x00561000      ; globals + label table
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
%define G_LABELS       G_BASE+128       ; 64 labels * 8 bytes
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

    ; --- parse CLI: zvux0 input.zx [-o output] ------------------------------
    cmp rdi, 2
    jb usage_error
    mov rax, [rsi+8]                    ; argv[1]
    mov [r15+G_IN], rax
    lea rax, [default_out]
    mov [r15+G_OUT], rax
    cmp rdi, 4
    jb args_ready
    mov rdi, [rsi+16]                   ; argv[2]
    lea rsi, [dash_o]
    call strcmp
    test rax, rax
    jnz args_ready
    mov rdi, [r15+G_ARGV]
    mov rax, [rdi+24]                   ; argv[3]
    mov [r15+G_OUT], rax
args_ready:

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

    ; --- lex the whole source ------------------------------------------------
    call lex_source

    ; --- first pass: register every fn and assign its label -------------------
    call register_functions

    ; --- emit generated program ---------------------------------------------
    ; _start of the GENERATED program (15 bytes):
    ;   e8 rel32        call main
    ;   48 89 c7        mov rdi,rax
    ;   b8 3c000000     mov eax,60
    ;   0f 05           syscall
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

    ; main prologue: push rbp / mov rbp,rsp / sub rsp,0x100 (32 locals)
    mov rax, LBL_MAIN
    call set_label
    EB 0x55
    EB 0x48
    EB 0x89
    EB 0xE5
    EB 0x48
    EB 0x81
    EB 0xEC
    E4 0x100

    mov qword [r15+G_TOK_POS], 0
    call cur_tok
    mov r13, rax                        ; r13 = current token pointer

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

.number:
    mov r9, r10                         ; absolute start pointer
    mov r13, r12                        ; start column
    xor r8, r8                          ; numeric value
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
    cmp byte [r10+1], '='
    je .op_eqeq
    mov rax, TK_EQ
    jmp .op_emit1
.bang_check:
    cmp byte [r10+1], '='
    je .op_ne
    mov rax, TK_BANG
    jmp .op_emit1
.lt_check:
    cmp byte [r10+1], '='
    je .op_le
    mov rax, TK_LT
    jmp .op_emit1
.gt_check:
    cmp byte [r10+1], '='
    je .op_ge
    mov rax, TK_GT
    jmp .op_emit1
.amp_check:
    cmp byte [r10+1], '&'
    jne .badchar
    mov rax, TK_ANDAND
    jmp .op_emit2
.pipe_check:
    cmp byte [r10+1], '|'
    jne .badchar
    mov rax, TK_OROR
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
    mov eax, [r15+G_TMP]
    mov [r14+TK_LEN], eax
    inc qword [r15+G_TOK_COUNT]
    ret

; ---------------------------------------------------------------------------
is_ident_start:  ; al -> rax bool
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
    cmp r10, 56                         ; labels 8..63 are free for functions
    jge .bad
    lea r11, [r15+ARENA_FUNCS]
    mov r12, r10
    shl r12, 5
    add r11, r12
    mov [r11], r8                       ; hash
    mov rax, r10
    add rax, 8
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
    mov qword [r15+G_IN_FUNC], 1
    ; prologue: push rbp / mov rbp,rsp / sub rsp,0x100 (32 locals)
    EB 0x55
    EB 0x48
    EB 0x89
    EB 0xE5
    EB 0x48
    EB 0x81
    EB 0xEC
    E4 0x100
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
    EB 0x89
    EB 0x7D
    jmp .disp
.a1:
    EB 0x89
    EB 0x75
    jmp .disp
.a2:
    EB 0x89
    EB 0x55
    jmp .disp
.a3:
    EB 0x89
    EB 0x4D
    jmp .disp
.a4:
    EB 0x44
    EB 0x89
    EB 0x45
    jmp .disp
.a5:
    EB 0x44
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
    cmp rax, TK_PRINT
    je .print
    cmp rax, TK_EXIT
    je .exit
    cmp rax, TK_RETURN
    je .return
    cmp rax, TK_IF
    je .if
    cmp rax, TK_WHILE
    je .while
    cmp rax, TK_FOR
    je .for
    cmp rax, TK_FN
    je .fn_decl
    cmp rax, TK_LBRACE
    je .block
    cmp rax, TK_SEMI
    je .empty
    cmp rax, TK_IDENT
    jne .bad
    cmp qword [r13+32+TK_KIND], TK_EQ   ; lookahead: name '='
    je .assign
    jmp .bad
.let:
    call parse_let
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
    mov rbx, [r13+TK_VAL]               ; variable name hash
    call next_tok                       ; consume name
    mov rax, TK_EQ
    call expect
    mov r12d, 1
    call parse_expr
    mov rax, rbx
    call lookup
    cmp rax, -1
    jne .found
    mov rbx, msg_unknown_var
    mov r12, msg_unknown_var.len
    call fatal
.found:
    mov rcx, rax
    EB 0x89                             ; mov [rbp+disp8],eax
    EB 0x45
    mov al, cl
    call emit_byte
    ret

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
    xor eax, eax                        ; label 0 -> direct target filled later
    xor ecx, ecx
    call add_patch
    mov rax, [r15+G_LAST_PATCH]
    mov [r15+G_PATCH_A], rax
    mov rax, TK_LBRACE
    call expect
    call parse_block_body
    EB 0xE9                             ; jmp end_label
    E4 0
    xor eax, eax
    xor ecx, ecx
    call add_patch
    mov rax, [r15+G_LAST_PATCH]
    mov [r15+G_PATCH_B], rax
    mov rax, [r15+G_PATCH_A]
    mov rcx, [r15+G_CODE_LEN]
    call set_patch_target
    cmp qword [r13+TK_KIND], TK_ELSE
    jne .no_else
    call next_tok
    cmp qword [r13+TK_KIND], TK_IF
    je .else_if
    mov rax, TK_LBRACE
    call expect
    call parse_block_body
    jmp .finish
.else_if:
    call parse_if
    jmp .finish
.no_else:
.finish:
    mov rax, [r15+G_PATCH_B]
    mov rcx, [r15+G_CODE_LEN]
    call set_patch_target
    ret

parse_while:
    call next_tok                       ; consume 'while'
    mov rax, [r15+G_CODE_LEN]
    mov [r15+G_LOOP_START], rax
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
    mov [r15+G_PATCH_A], rax
    mov rax, TK_LBRACE
    call expect
    call parse_block_body
    EB 0xE9                             ; jmp loop_start
    E4 0
    mov rax, 0
    mov rcx, [r15+G_LOOP_START]
    call add_patch
    mov rax, [r15+G_PATCH_A]
    mov rcx, [r15+G_CODE_LEN]
    call set_patch_target
    ret

parse_for:
    call next_tok                       ; consume 'for'
    mov qword [r15+G_PATCH_A], 0
    mov rax, TK_LPAREN
    call expect
    call parse_statement                ; init; (consumes its ';')
    mov rax, [r15+G_CODE_LEN]
    mov [r15+G_LOOP_START], rax         ; top of the loop = condition test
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
    mov [r15+G_PATCH_A], rax
    jmp .after_cond
.no_cond:
    call next_tok                       ; consume the second ';'
.after_cond:
    ; Source order is init;cond;step){body}, but generated order must be
    ; init; cond; body; step; jmp cond. Save the token indices and jump around.
    mov rax, [r15+G_TOK_POS]
    mov [r15+G_FOR_STEP_POS], rax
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
    mov [r15+G_FOR_AFTER_POS], rcx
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
    call parse_block_body               ; emits the loop body first
    mov rax, [r15+G_TOK_POS]            ; token after '}' -- resume here
    mov [r15+G_FOR_AFTER_POS], rax
    mov rax, [r15+G_FOR_STEP_POS]
    mov [r15+G_TOK_POS], rax
    call cur_tok
    mov r13, rax
    call parse_statement                ; then emit the step expression
    mov rax, [r15+G_FOR_AFTER_POS]
    mov [r15+G_TOK_POS], rax
    call cur_tok
    mov r13, rax
    EB 0xE9                             ; jmp loop_start
    E4 0
    xor eax, eax
    mov rcx, [r15+G_LOOP_START]
    call add_patch
    cmp qword [r15+G_PATCH_A], 0
    je .done
    mov rax, [r15+G_PATCH_A]
    mov rcx, [r15+G_CODE_LEN]
    call set_patch_target
.done:
    mov qword [r15+G_PATCH_A], 0
    ret
.bad:
    mov rbx, msg_rbrace
    mov r12, msg_rbrace.len
    call fatal

parse_let:
    call next_tok                       ; consume 'let'
    cmp qword [r13+TK_KIND], TK_IDENT
    je .name_ok
    mov rbx, msg_ident
    mov r12, msg_ident.len
    call fatal
.name_ok:
    mov rbx, [r13+TK_VAL]               ; name hash
    call next_tok
    mov rax, TK_EQ
    call expect
    mov r12d, 1
    call parse_expr                     ; generated eax holds value
    mov rax, rbx
    call add_sym                        ; rax = negative stack displacement
    mov rcx, rax
    EB 0x89                             ; mov [rbp+disp8],eax
    EB 0x45
    mov al, cl
    call emit_byte
    ret

parse_print:
    call next_tok
    mov rax, TK_LPAREN
    call expect
    mov r12d, 1
    call parse_expr
    mov rax, TK_RPAREN
    call expect
    EB 0x89                             ; mov edi,eax
    EB 0xC7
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
    EB 0x89                             ; mov edi,eax
    EB 0xC7
    EB 0xB8
    E4 60
    EB 0x0F
    EB 0x05
    ret

; Pratt expression parser. r12d = minimum precedence.
parse_expr:
    push r12
    call parse_primary
.ploop:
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
    EB 0x89                             ; mov edx,eax
    EB 0xC2
    EB 0x58                             ; pop rax
    EB 0x89                             ; mov ecx,edx
    EB 0xD1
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
    EB 0x89
    EB 0xC2
    EB 0x58
    EB 0x89
    EB 0xD1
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
    EB 0x89
    EB 0xC2
    EB 0x58
    EB 0x89
    EB 0xD1
    EB 0x0F                             ; imul eax,ecx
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
    EB 0x99                             ; cdq
    EB 0xF7                             ; idiv ecx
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
    EB 0x99                             ; cdq
    EB 0xF7                             ; idiv ecx
    EB 0xF9
    EB 0x89                             ; mov eax,edx
    EB 0xD0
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
    EB 0x50
    call next_tok
    mov r12d, 2
    call parse_expr
    call .bin_tail
    EB 0x85
    EB 0xC0
    EB 0x0F
    EB 0x95
    EB 0xC0
    EB 0x85
    EB 0xC9
    EB 0x0F
    EB 0x95
    EB 0xC1
    EB 0x08
    EB 0xC8
    EB 0x0F
    EB 0xB6
    EB 0xC0
    jmp .ploop
.andand:
    cmp r12d, 2
    jg .done_op
    EB 0x50
    call next_tok
    mov r12d, 3
    call parse_expr
    call .bin_tail
    EB 0x85
    EB 0xC0
    EB 0x0F
    EB 0x95
    EB 0xC0
    EB 0x85
    EB 0xC9
    EB 0x0F
    EB 0x95
    EB 0xC1
    EB 0x20
    EB 0xC8
    EB 0x0F
    EB 0xB6
    EB 0xC0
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
    pop r12
    ret

parse_primary:
    mov rax, [r13+TK_KIND]
    cmp rax, TK_INT
    je .int
    cmp rax, TK_TRUE
    je .true
    cmp rax, TK_FALSE
    je .false
    cmp rax, TK_BANG
    je .bang
    cmp rax, TK_IDENT
    je .ident
    cmp rax, TK_LPAREN
    je .paren
    mov rbx, msg_expr
    mov r12, msg_expr.len
    call fatal
.int:
    mov rcx, [r13+TK_VAL]
    EB 0xB8                             ; mov eax,imm32
    mov eax, ecx
    call emit_dword
    call next_tok
    ret
.true:
    EB 0xB8
    E4 1
    call next_tok
    ret
.false:
    EB 0xB8
    E4 0
    call next_tok
    ret
.bang:
    call next_tok
    mov r12d, 7
    call parse_expr
    EB 0x85                             ; test eax,eax
    EB 0xC0
    EB 0x0F                             ; sete al
    EB 0x94
    EB 0xC0
    EB 0x0F                             ; movzx eax,al
    EB 0xB6
    EB 0xC0
    ret
.ident:
    cmp qword [r13+32+TK_KIND], TK_LPAREN
    je .call
    mov rax, [r13+TK_VAL]
    call lookup
    cmp rax, -1
    jne .found
    mov rbx, msg_unknown_var
    mov r12, msg_unknown_var.len
    call fatal
.found:
    mov rcx, rax
    EB 0x8B                             ; mov eax,[rbp+disp8]
    EB 0x45
    mov al, cl
    call emit_byte
    call next_tok
    ret
.call:
    mov rax, [r13+TK_VAL]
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
    ret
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

lookup:                                 ; rax=hash -> rax=offset or -1
    xor rcx, rcx
.loop:
    cmp rcx, [r15+G_SYM_COUNT]
    jge .no
    lea rdx, [r15+ARENA_SYMS]
    mov r8, rcx
    shl r8, 5
    add rdx, r8
    mov rdx, [rdx]
    cmp rdx, rax
    je .yes
    inc rcx
    jmp .loop
.yes:
    lea rdx, [r15+ARENA_SYMS]
    mov r8, rcx
    shl r8, 5
    add rdx, r8
    mov rax, [rdx+8]
    ret
.no:
    mov rax, -1
    ret

add_sym:                                ; rax=hash -> rax=stack displacement
    mov rcx, [r15+G_SYM_COUNT]
    cmp rcx, 32
    jl .ok
    mov rbx, msg_too_many
    mov r12, msg_too_many.len
    call fatal
.ok:
    lea rdx, [r15+ARENA_SYMS]
    mov r8, rcx
    shl r8, 5
    add rdx, r8
    mov [rdx], rax
    mov r8, rcx
    inc r8
    neg r8
    shl r8, 3
    mov [rdx+8], r8
    inc qword [r15+G_SYM_COUNT]
    mov rax, r8
    ret

; ---------------------------------------------------------------------------
; print(int) routine emitted into generated code
; ---------------------------------------------------------------------------
emit_print_routine:
    EB 0x55                             ; push rbp
    EB 0x48
    EB 0x89
    EB 0xE5                             ; mov rbp,rsp
    EB 0x48
    EB 0x83
    EB 0xEC
    EB 0x40                             ; sub rsp,64
    EB 0x41
    EB 0x89
    EB 0xF8                             ; mov r8d,edi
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
    EB 0x45
    EB 0x85
    EB 0xC0                             ; test r8d,r8d
    JCC_LABEL 0x89, LBL_SIGN_DONE       ; jns sign_done
    EB 0x41
    EB 0xB3
    EB 0x01                             ; mov r11b,1
    EB 0x41
    EB 0xF7
    EB 0xD8                             ; neg r8d
    mov rax, LBL_SIGN_DONE
    call set_label
    EB 0x45
    EB 0x85
    EB 0xC0                             ; test r8d,r8d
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
    EB 0x45
    EB 0x85
    EB 0xC0                             ; test r8d,r8d
    JCC_LABEL 0x84, LBL_DONE            ; je done
    EB 0x44
    EB 0x89
    EB 0xC0                             ; mov eax,r8d
    EB 0x31
    EB 0xD2                             ; xor edx,edx
    EB 0xB9
    E4 10                               ; mov ecx,10
    EB 0xF7
    EB 0xF1                             ; div ecx
    EB 0x41
    EB 0x89
    EB 0xC0                             ; mov r8d,eax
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
    EB 0xBF
    E4 1                                ; mov edi,1
    EB 0xB8
    E4 1                                ; mov eax,1 (sys_write)
    EB 0x0F
    EB 0x05                             ; syscall
    EB 0xC9                             ; leave
    EB 0xC3                             ; ret
    ret

; ===========================================================================
; ELF WRITER (for the program generated from .zx)
; ===========================================================================
write_output:
    lea rdi, [r15+ARENA_ELF]
    ; e_ident
    lea rsi, [elf_ident]
    mov rcx, 16
    call memcpy
    ; e_type / e_machine / e_version
    lea rdi, [r15+ARENA_ELF+16]
    mov word [rdi], 2
    mov word [rdi+2], 0x3E
    mov dword [rdi+4], 1
    ; e_entry = 0x400078
    mov qword [rdi+8], 0x400078
    ; e_phoff = 0x40
    mov qword [rdi+16], 0x40
    ; e_shoff = 0
    mov qword [rdi+24], 0
    ; e_flags
    mov dword [rdi+32], 0
    ; e_ehsize / e_phentsize / e_phnum / e_shentsize / e_shnum / e_shstrndx
    mov word [rdi+36], 64
    mov word [rdi+38], 56
    mov word [rdi+40], 1
    mov word [rdi+42], 64
    mov word [rdi+44], 0
    mov word [rdi+46], 0
    ; program header at +64
    lea rdi, [r15+ARENA_ELF+64]
    mov dword [rdi], 1                  ; PT_LOAD
    mov dword [rdi+4], 5                ; R|X
    mov qword [rdi+8], 0                ; p_offset
    mov qword [rdi+16], 0x400000        ; p_vaddr
    mov qword [rdi+24], 0x400000        ; p_paddr
    mov rax, [r15+G_CODE_LEN]
    add rax, 120
    mov [rdi+32], rax                   ; p_filesz
    mov [rdi+40], rax                   ; p_memsz
    mov qword [rdi+48], 0x1000          ; p_align
    ; open output
    mov rdi, [r15+G_OUT]
    mov esi, 0x241                      ; O_WRONLY|O_CREAT|O_TRUNC
    mov edx, 0x1ED                      ; 0755
    mov eax, 2
    syscall
    cmp rax, -4095
    ja write_open_failed
    mov r14, rax
    ; write 120-byte header
    mov rdi, r14
    lea rsi, [r15+ARENA_ELF]
    mov rdx, 120
    mov eax, 1
    syscall
    ; write code
    mov rdi, r14
    lea rsi, [r15+ARENA_CODE]
    mov rdx, [r15+G_CODE_LEN]
    mov eax, 1
    syscall
    ; close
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
    lea r9, [rsp+31]
    test r8, r8
    jnz .loopstart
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

fatal:                                  ; rbx=message ptr, r12=message len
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
    mov edi, 1
    mov eax, 60
    syscall

usage_error:
    mov rbx, msg_usage
    mov r12, msg_usage.len
    call fatal
mmap_failed:
    mov rbx, msg_mmap
    mov r12, msg_mmap.len
    call fatal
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

default_out:    db "a.out", 0
dash_o:         db "-o", 0

msg_prefix:     db "zvux0: error at line "
.len           equ $ - msg_prefix
msg_colon:      db ":"
.len           equ $ - msg_colon
msg_space:      db " "
.len           equ $ - msg_space
msg_nl:         db 10
msg_usage:      db "usage: zvux0 input.zx [-o output]"
.len           equ $ - msg_usage
msg_mmap:       db "cannot allocate memory"
.len           equ $ - msg_mmap
msg_open:       db "cannot open input file"
.len           equ $ - msg_open
msg_read:       db "cannot read input file"
.len           equ $ - msg_read
msg_write:      db "cannot create output file"
.len           equ $ - msg_write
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
msg_ident:      db "expected identifier after let"
.len           equ $ - msg_ident
msg_expr:       db "expected expression"
.len           equ $ - msg_expr
msg_expected:   db "unexpected token"
.len           equ $ - msg_expected
msg_unknown_var: db "unknown variable"
.len           equ $ - msg_unknown_var
msg_too_many:   db "too many variables (limit: 32)"
.len           equ $ - msg_too_many
msg_unknown:    db "unknown token"
.len           equ $ - msg_unknown

file_end:
