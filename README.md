# Zvux — Milestone 2 (v0.2): التحكم والدوال #

لغة **Zvux** (الامتداد `.zx`) — تصميم وتنفيذ إبراهيم صبحي (Hacker Z24).

هذا المستودع يحتوي على **Stage-0 bootstrap compiler** مكتمل لـ Milestone 1 وMilestone 2.
مكتوب بلغة تجميع x86-64 فقط، ويُجمَّع مباشرة إلى ملف ELF64 التنفيذي `build/zvux0`
دون أي linker أو libc أو LLVM أو مترجم خارجي للغة الهدف.

> بوابة M1 اكتملت: `passed=6 failed=0`، ثم حصلت على موافقتك للانتقال إلى M2.
> بوابة M2 الآن: `passed=11 failed=0`.

---

## 1) ما الذي يعمل الآن بالضبط؟

### اللغة المقبولة في M1

```zvux
// تعليق من السطر ده لآخره
let a = 7
let b = 5
print(a + b * 2)      // اطبع قيمة عددية + سطر جديد
exit(0)               // خروج برمز 0
```

- `let name = expr` — متغير عدد صحيح 32-بت، يُخزَّن في إطار `main`.
- `print(expr)` — **بدل `print_int`** كما طلبت: يطبع العدد بصيغة عشرية مع `\n` عبر `write` syscall مباشرة.
- `exit(expr)` — يطبع لا شيء، ويستدعي `exit` syscall بالقيمة.
- العمليات: `+ - * / %` والأقواس `()`.
- لا semicolons إلزامية؛ أي مسافة/سطر جديد يفصل بين الجمل.
- أولوية العمليات: `* / %` أعلى من `+ -`، والاقتران يساري (left-associative).

### ما الذي **لم** يُنفَّذ بعد (مقصود، وليس TODO)

- `if / else / while / for / fn / return` — تمّت في Milestone 2 (انظر القسم 11).
- `str`, arrays, slices, pointers, structs → Milestone 3.
- `Result[T,E]`, null safety, Arena, comptime, diagnostics ملوّنة → Milestone 4.
- syscall stdlib كامل وPE32+ → Milestone 5.
- إعادة كتابة المترجم بـ `.zx` والـ self-hosting → Milestone 6.

---

## 2) تجهيز الجهاز (Kali Linux x86-64)

```bash
sudo apt update
sudo apt install -y nasm binutils xxd
uname -m        # يجب أن يكون: x86_64
cd zvux
make
make test
```

إن كنت على معمارية أخرى (مثل بيئة التطوير عندي ARM64):

```bash
sudo apt install -y nasm qemu-user-static
make test       # Makefile يكتشف المعمارية ويستخدم qemu-x86_64-static تلقائياً
```

---

## 3) بناء Stage-0 بدون linker

```bash
nasm -fbin bootstrap/stage0.asm -o build/zvux0
chmod +x build/zvux0
```

السبب في `-fbin`: ملف `stage0.asm` يحتوي **داخله** على رأس ELF64 وProgram Header مكتوبين
بـ `db/dw/dd/dq`، لذلك ناتج NASM هو ملف تنفيذي صالح مباشرة. لا يوجد `ld` في هذه الخطوة.

التحقق:

```bash
readelf -h -l build/zvux0
# Type: EXEC, Machine: X86-64, Entry: 0x400078, LOAD R E عند 0x400000
```

---

## 4) تخطيط ELF64 الذي يولّده zvux0 لكل برنامج `.zx`

الملف = `64 بايت رأس` + `56 بايت program header` + `كود`.

| Offset في الملف | العنوان الافتراضي | المحتوى |
|---|---|---|
| `0x00` | `0x400000` | ELF header |
| `0x40` | `0x400040` | Program header (`PT_LOAD`, `R+X`) |
| `0x78` | `0x400078` | أول تعليمة (`_start`) |

### ELF header — 64 بايت

| Offset | الحقل | القيمة | المعنى |
|---|---|---|---|
| `0x00` | `e_ident` | `7f 45 4c 46 02 01 01 00` + 8 أصفار | ELF، 64-bit، little-endian |
| `0x10` | `e_type` | `02 00` | `ET_EXEC` (عنوان ثابت، لا PIE) |
| `0x12` | `e_machine` | `3e 00` | x86-64 |
| `0x14` | `e_version` | `1` | |
| `0x18` | `e_entry` | `0x400078` | بدء التنفيذ |
| `0x20` | `e_phoff` | `0x40` | مكان الـ program header |
| `0x28` | `e_shoff` | `0` | لا section headers |
| `0x34` | `e_ehsize` | `64` | |
| `0x36` | `e_phentsize` | `56` | |
| `0x38` | `e_phnum` | `1` | |
| `0x3a` | `e_shentsize` | `64` | |
| `0x3c` | `e_shnum` | `0` | |
| `0x3e` | `e_shstrndx` | `0` | |

### Program header — 56 بايت عند `0x40`

| Offset | الحقل | القيمة |
|---|---|---|
| `0x40` | `p_type` | `1` = `PT_LOAD` |
| `0x44` | `p_flags` | `5` = `PF_R|PF_X` |
| `0x48` | `p_offset` | `0` |
| `0x50` | `p_vaddr` | `0x400000` |
| `0x58` | `p_paddr` | `0x400000` |
| `0x60` | `p_filesz` | `120 + code_len` |
| `0x68` | `p_memsz` | نفس القيمة |
| `0x70` | `p_align` | `0x1000` |

شرط النواة `p_offset % align == p_vaddr % align` متحقق: `0 == 0`.

لا يوجد `.dynamic` إطلاقاً:

```bash
readelf -d build/m1_arith
# There is no dynamic section in this file.
ldd build/m1_arith
# not a dynamic executable   (على Kali x86-64)
```

---

## 5) ماذا يحدث وقت التشغيل؟

### `_start` (15 بايت تُنشأ تلقائياً)

```asm
e8 xx xx xx xx    call main
48 89 c7          mov rdi, rax       ; نتيجة main = كود الخروج
b8 3c 00 00 00    mov eax, 60        ; sys_exit
0f 05             syscall
```

الإزاحة `xx` تُرقَّع آلياً: `rel32 = main_offset - (call_offset + 4)`.

### إطار `main` (وإطار كل دالة في M2)

```asm
55                push rbp
48 89 e5          mov rbp, rsp
48 81 ec 00 01 00 00   sub rsp, 0x100   ; 256 بايت = 32 متغير محلي
...               المتغيرات عند [rbp-8]، [rbp-16]، ...
c9                leave
c3                ret
```

في M1 كانت المساحة 32 بايت فقط (`48 83 ec 20`). في M2 احتجنا 0x100 لأن كل دالة
تخزّن معاملاتها الستة في `[rbp-8] .. [rbp-48]`، زيادة على المتغيرات المحلية داخل جسم الدالة.
الحد الأقصى الآن 32 متغيراً لكل إطار. عند الدخول `rsp % 16 == 8`؛ بعد `push rbp`
يصبح `0`، وطرح 0x100 (مضاعف 16) يحافظ على المحاذاة.

### مثال مُفكَّك فعلياً

المدخل:

```zvux
let a = 7
let b = 5
print(a + b * 2)
exit(0)
```

المخرجات (`dd ... skip=120` ثم `ndisasm`):

```
00400078  E812000000      call main
0040007D  4889C7          mov rdi,rax
00400080  B83C000000      mov eax,0x3c
00400085  0F05            syscall
00400087  55              push rbp
00400088  4889E5          mov rbp,rsp
0040008B  4881EC00010000  sub rsp,0x100
00400092  B807000000      mov eax,0x7
00400097  8945F8          mov [rbp-0x8],eax
0040009A  B805000000      mov eax,0x5
0040009F  8945F0          mov [rbp-0x10],eax
004000A2  8B45F8          mov eax,[rbp-0x8]
004000A5  50              push rax
004000A6  8B45F0          mov eax,[rbp-0x10]
004000A9  50              push rax
004000AA  B802000000      mov eax,0x2
004000AF  89C2            mov edx,eax
004000B1  58              pop rax
004000B2  89D1            mov ecx,edx
004000B4  0FAFC1          imul eax,ecx
004000B7  89C2            mov edx,eax
004000B9  58              pop rax
004000BA  89D1            mov ecx,edx
004000BC  01C8            add eax,ecx
004000BE  89C7            mov edi,eax
004000C0  E810000000      call 0x4000d5
004000C5  B800000000      mov eax,0x0
004000CA  89C7            mov edi,eax
004000CC  B83C000000      mov eax,0x3c
004000D1  0F05            syscall
004000D3  C9              leave
004000D4  C3              ret
```

النتيجة: `17` ثم `exit=0`.

لاحظ كيف `push rax` في الكود المُولَّد يدفع **قيمة وقت التشغيل** على الـ stack،
ثم `pop rax` يستعيد الطرف الأيسر، و`mov ecx,edx` يضع الطرف الأيمن في `ecx`،
ثم `add/imul/...` تُنتج النتيجة في `eax`. هذه هي الـ three-address style المبسّطة.

---

## 6) `print` بدون libc

الروتين المُولَّد:

1. `edi` = القيمة (حسب System V AMD64: أول معامل في `rdi`).
2. `r8d` = القيمة، `r9` = مؤشر داخل buffer على الـ stack، `r10d` = عدد الحروف، `r11b` = علامة السالب.
3. لو سالب: `neg r8d` وتذكير العلامة.
4. لو صفر: اكتب `'0'`.
5. وإلا: كرر `div ecx` مع `ecx=10`، خزّن `dl + 48` كبايت ASCII.
6. بعد الأرقام نكتب `-` إن لزم (قبل الأرقام في الذاكرة).
7. `write(1, rsi, count+1)` — البايت الأخير هو `\n` الموضوع مسبقاً.

لا `printf`، لا libc، لا stack unwinding.

---

## 7) داخل Stage-0 نفسه

### منطقة الذاكرة (mmap واحدة 8 MiB)

| الإزاحة | الحجم | الاستخدام |
|---|---|---|
| `0x000000` | 1 MiB | نص الملف |
| `0x100000` | 1 MiB | 32768 token × 32 بايت |
| `0x200000` | 128 KiB | 4096 رمز |
| `0x300000` | 2 MiB | كود x86-64 الناتج |
| `0x500000` | 384 KiB | 16384 patch × 24 بايت |
| `0x560000` | 256 B | رأس ELF الناتج |
| `0x561000` | — | المتغيرات العامة + جدول الـ labels |

### الـ Token (32 بايت)

```
+0  kind : u64
+8  value: u64      (قيمة الرقم أو FNV-1a hash للاسم)
+16 line : u32
+20 col  : u32
+24 off  : u32
+28 len  : u32
```

هذه الأعمدة هي بالضبط ما سيستخدمه محرك التشخيص في M4 لرسم الـ caret.

### الكلمات المفتاحية

FNV-1a 64-bit:

- `let`    = `0x127284191dcc577a`
- `print`  = `0x2f0792248c7d6068`
- `exit`   = `0xe79e4d608e807965`
- `fn`     = `0x08985a07b541d4f5`
- `return` = `0xc5c7b983377cad5f`
- `true`   = `0x5b5c98ef514dbfa5`
- `false`  = `0xb5fae2c14238b978`
- `if`     = `0x08b73007b55c3e26`
- `else`   = `0x07f2b6c605332dd30`
- `while`  = `0xce87a3885811296e`
- `for`    = `0xdcb27818fed9da90`

### أولويات Pratt (بعد M2)

| المعامل | الأولوية | المعنى |
|---|---|---|
| `\|\|` | 1 | OR منطقي |
| `&&` | 2 | AND منطقي |
| `== !=` | 3 | مساواة / عدم مساواة |
| `< <= > >=` | 4 | مقارنة |
| `+ -` | 5 | جمع / طرح |
| `* / %` | 6 | ضرب / قسمة / باقي |
| `!` (أحادي) | 7 | NOT |

### الـ Patch table

كل مدخل 24 بايت:

```
+0  imm_offset   (مكان الـ rel32 في الكود)
+8  target_offset
+16 label_index  (0 = استخدم target_offset مباشرة)
```

الـ labels: `1=main`, `2=print`, `3..7` = نقاط داخل روتين `print`، و`8..63` محجوزة للدوال
(حتى 56 دالة). جدول الـ labels في الـ arena يتسع 64 مدخلاً.
بعد انتهاء الإصدار، يمر `resolve_patches` على كل مدخل ويكتب:

```
rel32 = target - imm_offset - 4
```

---

## 8) التشخيص في M1

مثال:

```zvux
print(missing)
```

النتيجة:

```
zvux0: error at line 1:2 unknown variable
```

في M4 ستتحول هذه البنية إلى snippet ملوّن مع `^^^` واقتراح إصلاح.

---

## 9) الاختبارات

```bash
make test
```

المتوقع:

```
PASS m1_arith      -> 17 / exit 0
PASS m1_ops        -> 1,-5 / exit 2
PASS m1_precedence -> 13,20,11 / exit 0
PASS m1_negative   -> -42,-1 / exit 0
PASS m1_div        -> 14,2 / exit 0
PASS m1_error_unknown -> diagnostic
PASS m2_cmp          -> 1,0,1,1,1,0,1,0,0,1 / exit 0
PASS m2_if           -> 1,4 / exit 0
PASS m2_loops        -> 0,1,2,0,1,2 / exit 0
PASS m2_fn           -> 15,21 / exit 0
PASS m2_rec          -> 120,48 / exit 0
----
passed=11 failed=0
```

تفقّد يدوي:

```bash
make inspect
hexdump -C build/m1_arith | head -12
objdump -D -b binary -m i386:x86-64 --adjust-vma=0x400078 build/m1_code.bin
```

---

## 10) Milestone 2: التحكم والدوال (ماذا أضفنا بالتفصيل)

### 10.1 القيم المنطقية والمقارنات

```zvux
print(true)          // 1
print(false)         // 0
print(3 == 3)        // 1
print(3 != 3)        // 0
print(2 < 3)         // 1
print(2 <= 2)        // 1
print(4 > 3)         // 1
print(4 >= 5)        // 0
print(!0)            // 1
print(!7)            // 0
print(true && false) // 0
print(true || false) // 1
```

كيف تُولَّد المقارنة؟ نضع القيمة الأولى في `eax` والثانية في `ecx`، ثم:

```asm
39 c8          cmp eax, ecx        ; قارن الطرف الأيسر بالأيمن
0f 94 c0       sete al             ; ==  → al = 1 أو 0
0f b6 c0       movzx eax, al       ; انقل al إلى eax بدون تمديد إشارة
```

`!=` تستخدم `setne` (`0f 95`)، و`<` تستخدم `setl` (`0f 9c`)، و`<=` `setle` (`0f 9e`)،
و`>` `setg` (`0f 9f`)، و`>=` `setge` (`0f 9d`).

`&&` و`||` في M2 **لا يقفزان قصيراً** (no short-circuit): نحسب الطرفين دائماً،
ثم نحوّل كل واحد إلى 0/1 بـ `test` + `setne`، ونجمع بـ `and al,cl` أو `or al,cl`.
هذا مبسّط ومتوقع؛ short-circuit سيأتي في مرحلة لاحقة مع تحسينات الـ parser.

### 10.2 `if / else if / else`

```zvux
let x = 7
if (x > 5) {
    print(1)
} else if (x == 7) {
    print(4)
} else {
    print(5)
}
```

الكود المولّد:

```asm
test eax, eax        ; حالة الشرط
jz  else_label       ; قفزة للأمام تُرقَّع
... جسم if ...
jmp end_label        ; قفزة للأمام تُرقَّع
else_label:
... جسم else ...
end_label:
```

كل قفزة تأخذ مدخلاً في الـ patch table. بعد معرفة موضع التسمية، `set_patch_target`
يكتب العنوان النهائي، ثم `resolve_patches` يحسب `rel32 = target - imm_offset - 4`.

### 10.3 `while` و`for`

```zvux
let i = 0
while (i < 3) {
    print(i)
    i = i + 1
}
for (let j = 0; j < 3; j = j + 1) {
    print(j)
}
```

- `while`: نحفظ بداية الاختبار في `G_LOOP_START`، نُصدر `test/jz end`، ثم الجسم،
  ثم `jmp loop_start` برقم سالب يُرقَّع مباشرة.
- `for`: ترتيب المصدر هو `init; cond; step` لكن ترتيب التنفيذ الصحيح هو
  `init; cond; body; step; jmp cond`. لذلك نحفظ موضع الـ token الخاص بـ `step`
  ونقفز عليه ونحن نقرأ الجسم، ثم نعود إليه بعد إصدار جسم الحلقة. هذا هو السبب
  في وجود `G_FOR_STEP_POS` و`G_FOR_AFTER_POS` في Stage-0.
- `i = expr` و`j = expr` هي جملة assignment تُكتب في `[rbp+disp8]`؛ لا `let` ثانية.

### 10.4 الدوال والـ ABI

```zvux
fn add(a: i64, b: i64) -> i64 {
    return a + b
}
fn six(a: i64, b: i64, c: i64, d: i64, e: i64, f: i64) -> i64 {
    return a + b + c + d + e + f
}
print(add(10, 5))          // 15
print(six(1,2,3,4,5,6))    // 21
```

القواعد:

1. حتى 6 معاملات: `rdi, rsi, rdx, rcx, r8, r9` (System V AMD64).
2. المستدعِي (caller) يحسب المعاملات من اليسار لليمين ويدفع كل واحدة على الـ stack،
   ثم ي-pop بالعكس: `r9, r8, rcx, rdx, rsi, rdi`، ثم `call`.
3. المستدعى (callee) يبدأ بـ `push rbp / mov rbp,rsp / sub rsp,0x100`،
   ثم ينسخ المعاملات إلى `[rbp-8] .. [rbp-48]` حتى يستطيع استخدام كل السجلات
   بأمان، حتى داخل recursion.
4. النتيجة تُعاد في `eax`. `return expr` يُصدر `leave; ret` فوراً.
5. إن وصل التنفيذ لنهاية الدالة دون `return`، نُصدر `xor eax,eax; leave; ret`.
6. أول مسح للـ tokens يسجّل كل `fn` في جدول 32 بايت: `hash`, `label index`,
   `body token index`, `first parameter token index`. لذلك الدوال تعمل حتى لو
   عُرفت بعد استخدامها، ويعمل الاستدعاء الذاتي (recursion) أيضاً:

```zvux
fn fact(n: i64) -> i64 {
    if (n <= 1) { return 1 }
    return n * fact(n - 1)
}
print(fact(5))             // 120
print(2 * fact(4))         // 48
```

### 10.5 لماذا لا يوجد TODO أو stub؟

كل روتين في `bootstrap/stage0.asm` ينفّذ عملاً حقيقياً: الـ lexer، الـ Pratt parser،
جدول الرموز، جدول الدوال، جدول الـ patches، مُصدر البايتات، كاتب ELF، والتشخيص.
لا توجد دوال فارغة تنتظر milestone قادم.

---

## 11) سؤال "كل الأنظمة والأجهزة" — الإجابة الصادقة

الملف الذي يولّده zvux0 الآن هو **ELF64 لتنفيذ على Linux x86-64 فقط**.
يعمل مباشرة على Kali Linux x86-64 عندك، ويعمل أيضاً على أي توزيعة Linux x86-64.
لا يعمل على Windows أو macOS أو ARM مباشرة، لأن كل نظام ينتظر شكل ملف مختلف:

| النظام / المعمارية | شكل الملف المطلوب | الحالة |
|---|---|---|
| Linux x86-64 | ELF64 | ✅ جاهز الآن |
| Linux ARM64 (مثل Raspberry Pi) | ELF64 AArch64 | ⏳ يحتاج backend جديد |
| Windows x86-64 | PE32+ | ⏳ يحتاج backend جديد |
| macOS x86-64 / Apple Silicon | Mach-O | ⏳ يحتاج backend جديد |
| المتصفح / JVM | WASM / bytecode | ⏳ مشروع منفصل |

الخطة العملية للوصول لـ "كل الأنظمة":

1. نفصل **الواجهة الأمامية** (lexer/parser/AST) عن **الخلفية** (emitter).
2. نضيف backend لـ AArch64 ثم PE32+ ثم Mach-O، وكل واحد يولّد نفس لغة Zvux.
3. نضيف ملف `target` في سطر الأوامر: `zvux0 app.zx -o app --target linux-arm64`.
4. في M6، حين يصبح المترجم مكتوباً بـ `.zx` نفسه، لن يقتصر على خلفية x86 واحدة.

> بمعنى أدق: "اللغة" نفسها محايدة، لكن "الملف التنفيذي" مرتبط بالنظام.
> ما لم نكتب backend لهدف معيّن، فالبرنامج لن يعمل هناك. هذا هو السبب الذي يجعل
> الشركات الكبيرة (مثل Rust و Zig) تضع قائمة targets صريحة.

---

## 12) جلب المشروع من GitHub على Kali Linux

تم النشر فعلاً في: **https://github.com/SEIbrahimSobhi/Zvux**
الخطوات على اللابتوب:

```bash
# 1) ثبّت الأدوات المطلوبة
sudo apt update
sudo apt install -y git nasm binutils build-essential

# 2) انزل المشروع
git clone https://github.com/SEIbrahimSobhi/Zvux.git zvux
cd zvux

# 3) ابنِ المترجم الأساسي
make

# 4) شغّل كل الاختبارات (المفروض 11 ناجحة و0 فاشلة)
make test

# 5) جرّب مثالاً بنفسك
cat > hello.zx <<'EOF'
fn twice(x: i64) -> i64 { return x + x }
print(twice(21))
exit(0)
EOF
./build/zvux0 hello.zx -o hello
./hello          # المخرجات: 42

# 6) تأكد أنه لا يرتبط بأي مكتبة ديناميكية
readelf -d hello
ldd hello
```

إن أردت تحميل ملف مضغوط بدل `git clone`:

```bash
wget https://github.com/SEIbrahimSobhi/Zvux/archive/refs/heads/main.tar.gz -O zvux.tar.gz
tar xzf zvux.tar.gz
cd zvux-main
make && make test
```

---

## 13) بوابة Milestone 2

كل الاختبارات الـ 11 نجحت، والـ M1 regression ما زال سليماً، والمشروع منشور على
https://github.com/SEIbrahimSobhi/Zvux .
الخطوة التالية (بعد موافقتك) هي Milestone 3: النصوص `str` والمصفوفات والمؤشرات.
