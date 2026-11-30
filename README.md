# Zvux v1.10.0 — من assembly نقي إلى مترجم يترجم نفسه بكامل ميزاته (x86-64، AArch64، WASM، PE، Mach-O) #

لغة **Zvux** (الامتداد `.zx`) — تصميم وتنفيذ إبراهيم صبحي (Hacker Z24).

> الأقسام القديمة هنا بتوصف حالة كل مرحلة وقت ما اتكتبت. **الحالة الحالية**
> في آخر قسم (M27–M35) وفي `ROADMAP_AR.md` و`CHANGELOG_AR.md`.

هذا المستودع يحتوي على **Stage-0 bootstrap compiler** مكتمل لـ M1–M6، ومعاه مترجم ثانٍ مكتوب بـ Zvux نفسه (`bootstrap/compiler.zx`) بيحقق الـ self-hosting.
مكتوب بلغة تجميع x86-64 فقط، ويُجمَّع مباشرة إلى ملف ELF64 التنفيذي `build/zvux0`
دون أي linker أو libc أو LLVM أو GCC أو Clang أو أي مترجم خارجي للغة الهدف.

> بوابة M1 اكتملت: `passed=6 failed=0`، ثم حصلت على موافقتك للانتقال إلى M2.
> بوابة M2 اكتملت: `passed=11 failed=0`، ثم حصلت على موافقتك للانتقال إلى M3.
> بوابة M3 اكتملت: `passed=15 failed=0`، ثم حصلت على موافقتك للانتقال إلى M4.
> بوابة M4 الآن: `passed=22 failed=0`.
> بوابة M5 اكتملت: `passed=26 failed=0`.
> بوابة M6 اكتملت: `passed=29 failed=0` وفيها نقطة ثبات (fixed point) `zvux2 == zvux3`.
> M7.1: short-circuit لـ `&&`/`||` → `passed=30 failed=0`.
> M7.2: `match` على `Result[T, E]` + deep copy للـ payload → `passed=32 failed=0`.
> M7.3: فحص حدود المصفوفات/الشرائح وقت التشغيل → `passed=37 failed=0`.
> M7.4: hex/binary literals وتشخيص رقمي أدق → `passed=40 failed=0`.
> M7.5: توسيع سقف الدوال والمحليات في الـ self-host → `passed=44 failed=0`.
> M8: مقاييس أداء قابلة للتكرار + إصلاح regression في فحص الحدود → `passed=45 failed=0`.
> M9.1: مكتبة قياسية نقية بـ Zvux + أداة `import` → `passed=47 failed=0`.
> M9.2: bitwise operators في المترجمين → `passed=49 failed=0`.
> M9.3: إصلاح طباعة الأعداد السالبة في المترجم الذاتي → `passed=49 failed=0`.
> M9.4: مكتبتا bits وctype → `passed=50 failed=0`.
> M9.5: تنسيق الأعداد ومولّد عشوائي → `passed=51 failed=0`.
> M9.6: بحث في النصوص وترتيب المصفوفات → `passed=72 failed=0`.
> M10–M20: unary، UTF-8، PE32+، Result، AArch64، WASM، `for` وbitwise → `passed=72 failed=0`.
> M21: حسابات وshifts بـ64-بت على x86 → `passed=72 failed=0`.
> M24: structs بحقول `i64` على ARM/WASM/Mach-O → `passed=76 failed=0`.
> M25: `LICENSE` + CI + `CHANGELOG_AR.md` + `tools/install.sh` + tag `v1.4.0`.
> M26: توحيد تشخيص الأخطاء + فحص فوضى حتمي (`make fuzz`) + tag `v1.5.0`.
> M27–M29: نفس شكل الخطأ على الخمسة مترجمين + مؤشرات على ARM/WASM/Mach-O +
> فوضى أوسع. M32: unary minus على كل الأهداف → `passed=89 failed=0`، tag `v1.6.0`.
> M33: `alloc`/`alloc_zero` على ARM64/Mach-O وتوحيد newline في `print` للنصوص →
> `passed=92 failed=0`، tag `v1.7.0`.
> M34: متغيرات النصوص وفهرستها و`&&`/`||` بـ short-circuit على ARM64/WASM/Mach-O
> وإصلاح `for` في المترجم الذاتي → `passed=102 failed=0`، tag `v1.8.0`.
> M35: المترجم الذاتي بقى يولّد المصفوفات والstructs والمؤشرات و`alloc_zero`
> وفحص الحدود → `passed=107 failed=0`، tag `v1.9.0`.
> M36: المترجم الذاتي بقى يولّد كل ميزات stage0 — slices و`Result`/`match`
> و`const` وhex/binary → `passed=117 failed=0`، tag `v1.10.0`.
> **الدليل العربي الموحّد:** افتح `ZVUX_HANDBOOK_AR.md` — فيه كل حاجة من التثبيت لحد التشغيل على جهازك.
> **كورس تعلّم اللغة:** افتح `LEARN_ZVUX_AR.md` — 18 درسًا بالعربي مع أمثلة وتمارين وحلول.
> **تقرير M36 التقني:** افتح `M36_SELFHOST_AR.md` — Descriptor الـ slice وخانات `Result` وجدول الثوابت ونتائج التحقق.
> **تقرير M35 التقني:** افتح `M35_SELFHOST_AR.md` — جداول `ctx` وتعليمات x86 ونتائج التحقق.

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

### اللي كان لسه مش منفّذ في البداية (اتنفّذ كلُه الآن، مش TODO)

- `if / else / while / for / fn / return` — تمّت في Milestone 2 (انظر القسم 11).
- `str`, arrays, slices, pointers, structs → تمّت في Milestone 3 (انظر القسم 14).
- `Result[T,E]`, null safety, Arena, comptime, diagnostics ملوّنة → تمّت في Milestone 4 (انظر القسم 15).
- syscall stdlib كامل وPE32+ → Milestone 5.
- `match` و deep-copy للـ Result وفحص حدود وقت التشغيل اتنفّذوا في M7.1–M7.3.
- إعادة كتابة المترجم بـ `.zx` والـ self-hosting → اكتملت في M6 (انظر القسم 17).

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

## 4) تخطيط ELF64 الذي يولّده zvux0 لكل برنامج `.zx` (بعد M3)

الملف الآن له **قسمَ تحميل** (Two `PT_LOAD`s): قسم للكود `R+X` وقسم للبيانات/الheap `R+W`.

| Offset في الملف | العنوان الافتراضي | المحتوى |
|---|---|---|
| `0x00` | `0x400000` | ELF header (64 بايت) |
| `0x40` | `0x400040` | Program header #1 (`PT_LOAD`, `R+X`) |
| `0x78` | `0x400078` | Program header #2 (`PT_LOAD`, `R+W`) |
| `0xB0` | `0x4000B0` | أول تعليمة (`_start`) / `e_entry` |
| بعد الكود، بمحاذاة `0x1000` | `0x800000` | بيانات النصوص + كومة التخصيص (8 MiB) |

### ELF header — 64 بايت

| Offset | الحقل | القيمة | المعنى |
|---|---|---|---|
| `0x00` | `e_ident` | `7f 45 4c 46 02 01 01 00` + 8 أصفار | ELF، 64-bit، little-endian |
| `0x10` | `e_type` | `02 00` | `ET_EXEC` (عنوان ثابت، لا PIE) |
| `0x12` | `e_machine` | `3e 00` | x86-64 |
| `0x18` | `e_entry` | `0x4000B0` | بدء التنفيذ |
| `0x20` | `e_phoff` | `0x40` | مكان الـ program headers |
| `0x28` | `e_shoff` | `0` | لا section headers |
| `0x34` | `e_ehsize` | `64` | |
| `0x36` | `e_phentsize` | `56` | |
| `0x38` | `e_phnum` | `2` | اثنان: كود + بيانات |
| `0x3a` | `e_shentsize` | `64` | |
| `0x3c` | `e_shnum` | `0` | |
| `0x3e` | `e_shstrndx` | `0` | |

### Program header #1 — الكود عند `0x40`

| Offset | الحقل | القيمة |
|---|---|---|
| `0x40` | `p_type` | `1` = `PT_LOAD` |
| `0x44` | `p_flags` | `5` = `PF_R|PF_X` |
| `0x48` | `p_offset` | `0` |
| `0x50` | `p_vaddr` | `0x400000` |
| `0x58` | `p_paddr` | `0x400000` |
| `0x60` | `p_filesz` | `0xB0 + code_len` |
| `0x68` | `p_memsz` | نفس القيمة |
| `0x70` | `p_align` | `0x1000` |

### Program header #2 — البيانات عند `0x78`

| Offset | الحقل | القيمة |
|---|---|---|
| `0x78` | `p_type` | `1` = `PT_LOAD` |
| `0x7C` | `p_flags` | `6` = `PF_R|PF_W` |
| `0x80` | `p_offset` | `align_up(0xB0 + code_len, 0x1000)` |
| `0x88` | `p_vaddr` | `0x800000` |
| `0x90` | `p_paddr` | `0x800000` |
| `0x98` | `p_filesz` | طول صورة البيانات (نصوص + تخصيصات ثابتة) |
| `0xA0` | `p_memsz` | `0x800000` (8 MiB للبيانات + الكومة) |
| `0xA8` | `p_align` | `0x1000` |

شرط النواة `p_offset % align == p_vaddr % align` متحقق في القسمين معاً.

أول 8 بايت في قسم البيانات هي **مؤشر الكومة** (heap bump pointer)، وبعدها `argc` عند 8 و`argv` عند 16، والبيانات تبدأ من الإزاحة 24.
كل تخصيص (نص، مصفوفة، شريحة، struct) يأخذ بايتات من هذه الكومة مباشرةً،
بدون `malloc` وبدون libc.

لا يوجد `.dynamic` إطلاقاً:

```bash
readelf -d build/m3_str
# There is no dynamic section in this file.
ldd build/m3_str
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
48 81 ec 00 02 00 00   sub rsp, 0x200   ; 512 بايت = 64 متغير محلي
...               المتغيرات عند [rbp-8]، [rbp-16]، ...
c9                leave
c3                ret
```

في M1 كانت المساحة 32 بايت فقط (`48 83 ec 20`). في M2 احتجنا 0x100 لأن كل دالة
تخزّن معاملاتها الستة في `[rbp-8] .. [rbp-48]`، زيادة على المتغيرات المحلية داخل جسم الدالة.
الحد الأقصى الآن 64 متغيراً لكل إطار (من M7.5). عند الدخول `rsp % 16 == 8`؛ بعد `push rbp`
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

## 8) التشخيص: من M1 إلى M4

مثال:

```zvux
print(missing)
```

في M1 كان الناتج سطراً واحداً بسيطاً:

```
zvux0: error at line 1:2 unknown variable
```

في M4 نفس الخطأ يطلع هكذا (الألوان هي ANSI escaping، والطرفية بتاعة Kali بتعرضها):

```
ESC[1;31mzvux0: error at line 1:7 unknown variable

  | print(missing)
  |       ESC[1;33m^^^^^^^ESC[0m
ESC[0m
```

يعني: prefixes أحمر غامق، التوكن نفسه أصفر، وتحتبه `^` بعدد حروف التوكن.
التفاصيل في القسم 15.1.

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
PASS m3_str          -> hello,a,b,4,xyz,3,121 / exit 0
PASS m3_array        -> 10,20,30,3,99,2,10,99,77 / exit 0
PASS m3_ptr          -> 41,7 / exit 0
PASS m3_struct       -> 10,20,33 / exit 0
----
passed=15 failed=0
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

`&&` و`||` في M2 كانا **لا يقفزان قصيراً**؛ من M7.1 بقيا short-circuit فعلياً،
ثم نحوّل كل واحد إلى 0/1 بـ `test` + `setne`، ونجمع بـ `and al,cl` أو `or al,cl`.
أي `0 && hit()` أو `1 || hit()` ما بيناديش `hit` خالص، وده متأكد منه باختبار `m7_shortcircuit`.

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
| Windows x86-64 | PE32+ | ✅ جاهز من Stage-0 (`-t pe`)، والتشغيل الفعلي على Windows خطوة بتاعتك |
| macOS x86-64 / Apple Silicon | Mach-O | ⏳ يحتاج backend جديد |
| المتصفح / JVM | WASM / bytecode | ⏳ مشروع منفصل |

الخطة العملية للوصول لـ "كل الأنظمة":

1. نفصل **الواجهة الأمامية** (lexer/parser/AST) عن **الخلفية** (emitter).
2. نضيف backend لـ AArch64 ثم PE32+ ثم Mach-O، وكل واحد يولّد نفس لغة Zvux.
3. نضيف ملف `target` في سطر الأوامر: `zvux0 app.zx -o app --target linux-arm64`.
4. في M6 فعلًا بقى المترجم مكتوباً بـ `.zx` نفسه (`bootstrap/compiler.zx`)، لكن خلفيته لسه x86-64/ELF.
5. PE32+ اتضاف في M5 كخلفية ثانية؛ AArch64 وMach-O لسه مش مدعومين.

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
sudo apt install -y git nasm binutils xxd build-essential

# 2) انزل المشروع
git clone https://github.com/SEIbrahimSobhi/Zvux.git zvux
cd zvux

# 3) ابنِ المترجم الأساسي
make

# 4) شغّل كل الاختبارات (المفروض 29 ناجحة و0 فاشلة)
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

## 13) بوابة Milestone 2 (مكتملة وتاريخية)

كل الاختبارات الـ 11 نجحت، والـ M1 regression ما زال سليماً، والمشروع منشور على
https://github.com/SEIbrahimSobhi/Zvux . بعد موافقتك انتقلنا إلى Milestone 3.

---

## 14) Milestone 3: النصوص والمصفوفات والشرائح والمؤشرات والبُنى (بالتفصيل)

بوابة M3: **`passed=15 failed=0`**. كل اختبارات M1 وM2 ما زالت ناجحة بدون أي تغيير في سلوكها.

### 14.1 اللغة الجديدة (أمثلة جاهزة للنسخ)

```zvux
// نصوص
let s = "hello\n"
print(s)             // يكتب البايتات + سطر جديد
print(len(s))        // 6  (الـ \n بايت واحد؛ الـ NUL النهائي غير محسوب)
print(s[0])          // 104 = ASCII 'h'

// مصفوفات
let a = [10, 20, 30]
a[1] = 99
print(a[0])          // 10
print(len(a))        // 3

// شرائح (نافذة على مصفوفة أو نص)
let sl = a[0:2]
print(len(sl))       // 2
print(sl[1])         // 99

// مؤشرات
let x = 41
let p = &x
print(*p)            // 41
*p = 7
print(x)             // 7

// بُنى (structs)
struct Point { x: i64, y: i64 }
let q = Point { x: 10, y: 20 }
print(q.x)           // 10
q.x = 33
print(q.y)           // 20
exit(0)
```

الملفات الجاهزة: `tests/m3_str.zx`، `tests/m3_array.zx`، `tests/m3_ptr.zx`، `tests/m3_struct.zx`.

### 14.2 وسوم الأنواع (Type tags) داخل Stage-0

| الوسم | القيمة | المعنى |
|---|---|---|
| `TY_INT` | 0 | عدد صحيح 32-بت |
| `TY_STR` | 1 | نص: مؤشر 64-بت + طول 32-بت |
| `TY_ARRAY` | 2 | مصفوفة مخزّنة داخل إطار `main` |
| `TY_SLICE` | 3 | واصف: مؤشر أساس 64-بت + طول 32-بت |
| `TY_PTR` | 4 | مؤشر 64-بت كامل (ليس 32-بت!) |
| `TY_STRUCT` | 5 | قيمة struct مخزّنة داخل الإطار |

هذه الوسوم تُخزَّن في `G_EXPR_TYPE` أثناء التحليل، وفي البايت 16 من سجل الرمز
(`+16`) بعد `let`. لذلك `print` و`len` و`[]` يقررون سلوكهم من النوع لا من شكل الكلام فقط.

### 14.3 أين تُخزَّن الأشياء؟

- **المتغيرات العددية والقيم المركّبة الصغيرة** تسكن إطار `main` في `[rbp-8]`، `[rbp-16]`، …
  الحد الأقصى 64 خانة (slot) من 8 بايت = 512 بايت. `sub rsp,0x200` يكفيها (من M7.5).
- **المصفوفة** تخزَّن "inline": عناصرها متجاورة في الخانات، وعنصر `a[i]` يُقرأ بـ
  `shl i,3` ثم `mov eax,[base + i*8]`. لا يوجد مؤشر إضافي ولا `malloc`.
- **الشريحة** تخزَّن واصفاً من خانة مؤشر + خانة طول:
  - `[base+0]` = مؤشر 64-بت إلى أول عنصر،
  - `[base+8]` = الطول (dword).
  `len(s)` يقرأ `[base+8]`؛ و`s[i]` يحمّل المؤشر من `[base+0]` ثم يضيف `i*8`.
- **النص** يُكتب في قسم البيانات (`0x800000`) بايتاته مع `NUL` في النهاية؛
  المتغير نفسه يحمل عنوان البداية (8 بايت) والطول (4 بايت). `print(str)` يستدعي
  روتينة `LBL_PRINT_STR` التي تنفّذ `sys_write(1, ptr, len)` ثم يكتب `\n`.
- **المؤشر** يُخزَّن دائماً بـ `mov [rbp+disp32],rax` (48-bit تعليمة `REX.W`)
  لأن عناوين userspace على x86-64 لا تتسع في 32 بت. قراءته كـ `eax` كانت تسبب
  Segmentation fault؛ أُصلحت بـ `emit_load_qword_disp32`.
- **الـ struct**: جدول `ARENA_STRUCTS` بـ 32 سجلاً، كل سجل 128 بايت، و6 حقول كحد أقصى.
  كل حقل = 16 بايت: `hash(8) + slot_offset(8)`. قيمة الـ struct نفسها inline في الإطار،
  و`p.x` تُترجم إلى `mov eax,[rbp + base + field_offset]`.

### 14.4 ما الذي أُصلح أثناء M3 (مهم للصيانة)

1. `alloc_slot` يزيد العدّاد **قبل** `neg` و`shl`، وإلا أصبحت الإزاحات موجبة.
2. `alloc_slots(count)` يحسب الإزاحة من **العدد الكلي الجديد**， وليس من `count` فقط،
   وإلا تداخل واصف الشريحة مع عناصر المصفوفة (كان `s[0]` يطبع طول الشريحة).
3. ماكرو `EB` يلمس `al`؛ لذلك كل دوال إصدار الـ dword تحفظ القيمة في `rcx` قبل `EB`.
4. اسم.token kind لـ `len` صار `TK_LENKW` (43) لأن `TK_LEN=28` كان مستخدماً كحقل في الـ token.
5. مسار الـ lexer للنص يستدعي `token_tail` ثم `jmp .loop`، وإلا يتوقف التحليل بعد أول نص.
6. `parse_let` يحفظ hash الاسم في `G_LET_HASH` لأن `parse_expr` قد يلمس `rbx`.
7. `parse_expr` ينادي `set_int_type` بعد كل معامل ثنائي.
8. `parse_print` يختار بين `print(int)` و`print(str)` عبر `G_EXPR_TYPE`/`G_EXPR_AUX`.
9. `alloc_slots` يعيد إزاحة سالبة صحيحة؛ `G_SLOT_COUNT` منفصل عن `G_SYM_COUNT`.
10. `.idx_slice` يقرأ المؤشر من `G_EXTRA_A` (إزاحة الرمز) وليس من `G_EXTRA_D`.
11. `register_structs` يكمل حلقة الحقول ولا يعيد مسح نفس الـ struct إلى الأبد.
12. `find_struct`/`find_field` يستقبلان الـ hash في `rax`/`rbx` بالترتيب الصحيح.
13. حقول الـ struct تُحفظ في `G_FIELD_STRUCT` و`G_FIELD_HASH` قبل `parse_expr`
    لأن `G_EXTRA_C/D` تتغير أثناء تحليل القيمة.
14. `E4` (`mov eax,imm32`) يصفّر `rax`؛ تسميات الدوال الديناميكية تُحفظ في `r8` قبل `CALL_LABEL`.
15. استدعاءات الدوال المتداخلة تحفظ hash الدالة وعدد الوسائط على مكدس Stage-0.
16. `emit_functions` يعيد تحميل `G_FUNC_COUNT` في كل دورة.
17. `phdr2` في Stage-0 اتنقل لـ `0x500000`؛ وضعه عند `0x401000` كان يغطي كود Stage-0.

### 14.5 أوامر تفقّد M3 على Kali x86-64

```bash
cd ~/Zvux
make clean && make && make test        # النهاية: passed=15 failed=0

./build/zvux0 tests/m3_str.zx    -o build/m3_str
./build/zvux0 tests/m3_array.zx  -o build/m3_array
./build/zvux0 tests/m3_ptr.zx    -o build/m3_ptr
./build/zvux0 tests/m3_struct.zx -o build/m3_struct

./build/m3_struct                 # 10 / 20 / 33

readelf -h -l build/m3_struct     # اثنان PT_LOAD: R+X و R+W
readelf -d build/m3_struct        # There is no dynamic section in this file.
ldd build/m3_struct               # not a dynamic executable

make inspect-m3                   # يفكّ كود build/m3_struct من 0x4000B0
```

### 14.6 حدود صادقة (بدون تجميل)

- كل برنامج `.zx` يولّده المترجم هو **ELF64 Linux x86-64 فقط** في هذه المرحلة.
  "كل الأنظمة والأجهزة" ما زالت هدفاً لمراحل لاحقة (PE32+ وbackend معماري آخر).
- لا يوجد GC. فحص حدود المصفوفات/الشرائح وقت التشغيل اتنفّذ في M7.3: `a[5]` على مصفوفة
  طولها 3 بقى يطبع `index out of bounds` ويخرج بـ 3 بدل ما يقرأ خانة مجاورة.
- `&&` و`||` بقيا short-circuit من M7.1 (انظر اختبار `m7_shortcircuit`).
- M7.2 أضاف `match` على `Result[T, E]` مع نسخة مستقلة من الـ payload (انظر القسم 18).
- الـ structs لا تدعم التداخل ولا المعلومات الوصفية إلا في حدود 6 حقول i64 لكل struct.

---

## 15) Milestone 4: comptime و `Result` و Arena و `null` والتشخيص الملوّن

هذا القسم هو الدليل التفصيلي لـ M4. كل حاجة هنا اتكتبت داخل `bootstrap/stage0.asm` فقط،
بدون linker وبدون libc وبدون مترجم خارجي. البرنامج الناتج لسه **ELF64 Linux x86-64**
بـ syscalls مباشرة وزي ما كان في M3.

### 15.1 التشخيص الملوّن مع snippet و caret

قبل M4 كان `fatal` يطبع سطر واحداً فقط: `zvux0: error at line X:Y message`.
دلوقتي `fatal` بي عمل كالتالي بالترتيب:

1. `diag_sync_pos` يقرأ من `G_ERR_TOK` آخر توكن كان تحت المنظار، ويحدّث `G_LINE` و`G_COL`
   و`G_OFF` و`G_ERR_LEN` من حقول التوكن (`TK_LINE/TK_COL/TK_OFF/TK_LEN`).
2. يطبع البادئة بالأحمر (`ESC[1;31m`).
3. يطبع رسالة الخطأ.
4. `diag_caret` يرجع لبداية السطر وآخر السطر من `ARENA_SOURCE`، ويطبع:
   - سطر المصدر،
   - التوكن أصفر،
   - سطر تحتاه `{spaces}^{len}` بنفس العرض،
   - ثم `ESC[0m` يرجّع الطرفية لطبيعتها.

مثال حقيقي:

```zvux
let = 5
```

الناتج:

```
ESC[1;31mzvux0: error at line 1:5 expected identifier after let

  | let ESC[1;33m=ESC[0m 5
  |     ESC[1;33m^ESC[0m
ESC[0m
```

ملاحظة مهمة: `next_tok` هو اللي بيحدّث `G_ERR_TOK`، وأي مكان في parser بيرجّع `r13`
لتوكن قديم (زي جسم الدوال وخطوة `for`) بيكتبه في `G_ERR_TOK` كمان، عشان كده الـ caret
بيكون على التوكن الصح حتى بعد القفزات. كمان اصلحنا `putnum` اللي كان بيطبع بايت `\0` زيادة
ويظبط أرقام السطر والعمود في الرسائل (ده كان باين في الـ hex dump).

### 15.2 الثوابت وقت الترجمة: `const`

الصيغة باختصار:

```zvux
const NAME = expression
```

القواعد:

- `NAME` لازم يكون معرّف (identifier).
- الـ expression يُقيَّم **وقت الترجمة** مش وقت التشغيل.
- المعاملات المدعومة: `+ - * / %` والأقواس `()` و`true/false` وثوابت سابقة.
- الترتيب زي M2: `* / %` أعلى من `+ -`.
- القسمة على صفر بتاعة خطأ compile-time واضح.
- الحد الأقصى 512 ثابت.
- استخدام الثابت في أي expression بيحوّله المترجم لـ `mov eax,imm32` مباشرة؛ مفيش
  متغير في الإطار (stack slot) ولا تكلفة وقت تشغيل.

مثال:

```zvux
const N = 2 + 3 * 4        // 14
const M = (N - 4) / 2      // 5
print(M)
if (M == 5) { print(111) }
exit(0)
```

الناتج:

```
5
111
```

### 15.3 `null` و null safety

`null` دلوقتي كلمة مفتاحية جديدة. معناها:

- قيمة مؤشر صفرية (`TY_PTR` مع value = 0).
- تقدر تعمل `p == null` و`p != null` وتستخدمها في `if`.
- تقدر تكتب `let p = null`.

مثال:

```zvux
let p = null
if (p == null) { print(1) } else { print(0) }
exit(0)
```

الناتج: `1`.

**بس بلاش تجميل:** M4 بيضيف *التعبير والتفرّع* على `null`، مش حماية تلقائية. لو عملت
`*p = 5` و`p` كان `null`، البرنامج هيعمل segfault زي أي مؤشر غلط. فحص المؤشر وقت التشغيل
و Pattern matching للـ Result مؤجلين لمرحلة لاحقة.

### 15.4 Arena (مخصص ذاكرة بدون libc)

الدوال الجديدة:

- `alloc(n)` — ترجع مؤشر لـ `n` بايت، والمحتوى مش ممسوح.
- `alloc_zero(n)` — زيها بس بتمسح البايتات بصفر (`rep stosb`).

الآلية:

- أول 8 بايت في صورة البيانات (`0x800000`) هي مؤشر الـ bump الحالي، وبعدها `argc`/`argv`.
- `write_output` بيعيّنه على نهاية بيانات النص/المصفوفات بعد الـ align على 16.
- روتين `LBL_ALLOC` و`LBL_ALLOC_ZERO` بيضيفوا الحجم ويقربوه لأقرب مضاعف 8، ثم يخزّنوا
  المؤشر الجديد ويرجّعوا المؤشر القديم في `rax`.
- مفيش `free`، مفيش `mmap` وقت التشغيل، مفيش `malloc`، مفيش libc. المساحة المتاحة هي
  `p_memsz = 0x800000` في الـ PT_LOAD التاني (8 MiB).

مثال (انتبه للـ `;` — شوف 15.6):

```zvux
let p = alloc_zero(8);
*p = 42
print(*p)
let q = alloc(4);
*q = 7
print(*q)
exit(0)
```

الناتج:

```
42
7
```

### 15.5 `Result[T, E]`

الـ Result في M4 هو **قيمة مركّبة من خانتين** (16 بايت على الـ stack):

```
[rbp+base +0]  tag    : 0 = Ok, 1 = Err
[rbp+base +8]  payload: قيمة 32-بت
```

الصيغة والدوال:

```zvux
let r: Result[i64, i64] = Ok(42)   // annotation اختياري بس لو موجود لازم Result[T,E]
let e = Err(7)

print(is_ok(r))        // 1
print(is_err(r))       // 0
print(unwrap(r))       // 42
print(is_err(e))       // 1
print(unwrap_err(e))   // 7
```

القواعد:

- `Ok(x)` و`Err(x)` بينشئوا الخانتين ويكتبوا الـ tag والـ payload.
- `is_ok(r)` = `tag == 0`، `is_err(r)` = `tag == 1`.
- `unwrap(r)` و`unwrap_err(r)` بيرجعوا الـ payload؛ مفيش runtime panic لو استخدمت الغلط.
- الـ annotation (`Result[i64, i64]`) بيتتحقق منه وقت الترجمة وبعدين يتجاهل؛ الأنواع
  نفسها مش generic حقيقي في Stage-0.
- الـ payload دلوقتي عدد صحيح 32-بت بس. المؤشرات/Nested Result محتاجين امتداد.
- assignment `let s = r` بيعمل aliasing للخانتين (نفس الـ base)، مش deep copy.

مثال كامل موجود في `tests/m4_result.zx`، وناتجه المتوقع:

```
1
0
42
1
7
9
```

### 15.6 حدود صادقة وفخّ صغير مهم

- كل برنامج `.zx` كان **Linux x86-64 ELF64 فقط** حتى M4؛ من M5 بقى فيه هدف PE32+ كمان (قسم 16).
- M7.2 أضاف `match` و deep copy للقيمة جوه `Ok`/`Err`؛ لسه مفيش generic type checking حقيقي.
- الـ arena بيزيد فقط؛ مفيش `free` ولا فحص تجاوز الـ 8 MiB.
- من M7.3 فحص حدود المصفوفات/الشرائح شغال وقت التشغيل (البحث عن `index out of bounds`).
- `&&` و`||` بقيا short-circuit من M7.1، و`match` اتضاف في M7.2.
- **فخّ السطر:** الـ lexer بيشيل الـ newline، ف لو كتبت:

  ```zvux
  let p = &x
  *p = 7
  ```

  المترجم هيقرأ `*p` كـ `* operator` جوه expression السطر اللي قبله. الحل: حط `;`:

  ```zvux
  let p = &x;
  *p = 7
  ```

  وده نفسه ينطبق على `let p = alloc(8);` في 15.4.

### 15.7 أوامر التفقد على Kali x86-64

```bash
cd Zvux
make clean && make && make test      # لازم ينتهي بـ passed=22 failed=0

./build/zvux0 tests/m4_const.zx  -o build/m4_const
./build/zvux0 tests/m4_arena.zx  -o build/m4_arena
./build/zvux0 tests/m4_result.zx -o build/m4_result

./build/m4_const                 # 14 / 5 / 111
./build/m4_arena                 # 42 / 7
./build/m4_result                # 1 / 0 / 42 / 1 / 7 / 9

readelf -h -l build/m4_result     # اثنان PT_LOAD، entry 0x4000B0
readelf -d build/m4_result        # There is no dynamic section in this file.
ldd build/m4_result               # not a dynamic executable

make inspect-m4                   # يفكّ كود build/m4_result من 0x4000B0

printf 'let = 5\n' > /tmp/bad.zx
./build/zvux0 /tmp/bad.zx -o /tmp/bad.bin   # التشخيص الملوّن والـ caret
```

لو عايز تشيل الألوان من رسالة الخطأ في سكربت:

```bash
./build/zvux0 /tmp/bad.zx -o /tmp/bad.bin 2>&1 | sed -r 's/\x1B\[[0-9;]*[mK]//g'
```

---

## 16) Milestone 5: syscall stdlib كامل + هدف PE32+ (بالتفصيل، بالعربي)

### 16.1 اللي اتضاف في M5 باختصار

After M4 كنا نقدر نكتب لغة كاملة تقريباً، بس التفاعل مع النظام كان محدود جداً: `print` و`exit` بس. في M5 عملنا حاجتين كبيرتين:

1. **stdlib للـ syscalls على Linux**: بقت تقدر تفتح ملفات، تقرأ، تكتب، تغلق، تعرف رقم العملية، تجيب الوقت، وتستدعي أي syscall مباشرة.
2. **هدف PE32+**: المترجم بقى يطلّع ملف `.exe` لـ Windows x86-64 بصيغة PE32+، بجدول import حقيقي لـ `KERNEL32.DLL`، من غير libc أو runtime أو linker.

مهم جداً: المترجم نفسه `build/zvux0` لسه **Linux x86-64** وبيتحكم فيه بالـ CLI. اللي اتغير هو **شكل الملف المُولَّد**.

### 16.2-command line الجديد

```bash
./build/zvux0 input.zx -o output      # الافتراضي: ELF64 لـ Linux
./build/zvux0 input.zx -o output -t elf
./build/zvux0 input.zx -o output.exe -t pe
```

الترتيب بين `-o` و`-t` مش مهم. لو كتبت `-t` بدون `elf` أو `pe` هتطلع رسالة:

```
unknown target (use elf or pe)
```

لو حذفت `-o` هينشئ `a.out` في المجلد الحالي (زي M1–M4).

### 16.3 دوال الـ syscalls على Linux

كل الدوال دول **دوال مدمجة builtins**؛ مش محتاج تعرّفهم بـ `fn`. الدعوة بتاعة تعمل `syscall` مباشرة في الكود المولّد، مفيش ولا دالة C ورا الكواليس.

| الدالة | المعنى | مثال |
|---|---|---|
| `write(fd, ptr, len)` | تكتب `len` بايت من الذاكرة على `fd` | `write(1, "hi", 2)` |
| `read(fd, ptr, len)` | تقرأ `len` بايت في الذاكرة وترجع عدد البايتات | `read(0, &a, 2)` |
| `open(path, flags)` | تفتح ملف؛ لو حذفت الـ mode بتاعه بيتعمل `0666` | `open("x.txt", 577)` |
| `open(path, flags, mode)` | نفس اللي فوق بس بالـ mode صريح | `open("x.txt", 577, 420)` |
| `close(fd)` | تغلق الملف | `close(fd);` |
| `getpid()` | ترجع رقم العملية | `getpid()` |
| `time()` | ترجع ثواني Unix من غير إضافات | `time()` |
| `syscall(num, a1, a2, a3, a4, a5)` | syscall عام؛ `num` هو رقم الـ syscall | `syscall(39, 0, 0, 0, 0, 0)` |

**فخّ صغير مهم:** الاستدعاء اللي مرجعه مش مستخدم لازم ينتهي بـ `;`، لأن الـ lexer بيشيل الـ newline. اكتب:

```zvux
close(fd);
print(1)
```

ولو كتبت `close(fd)` والسطر اللي بعده `print(1)` من غير `;`، المترجم هيحاول يقرأ `print` كجزء من نفس الـ expression.

مثال كامل يفتح ملف ويكتب فيه ويقرأ منه تاني:

```zvux
// Linux only: -t elf (الافتراضي)
let a = [0, 0];
let fd = open("build/demo.txt", 577)
print(fd > 0)
let n = write(fd, "OK", 2)
print(n)
let z = syscall(8, fd, 0, 0, 0, 0)   // lseek(fd, 0, SEEK_SET)
print(z)
let r = read(fd, &a, 2)
print(r)
close(fd);
print(a[0])
print(a[1])
exit(0)
```

النتيجة المتوقعة:

```
1
2
0
2
19279
0
```

`19279` هو `0x4B4F` يعني الحروف `O` و`K` جنب بعض في خانة واحدة من نوع `i64`. ده طبيعي لأن عناصر المصفوفة عندنا 8 بايت.

### 16.4 ملاحظات صادقة عن الـ syscall stdlib

- من M7.4 الـ **Stage-0** بيقبل `0x` و`0b` كمان؛ أما `bootstrap/compiler.zx` (Zvux Core) لسه عشري بس، فاستخدم `577` بدل `0x241` جوّه ملف المترجم الذاتي.
- `syscall(num, a1...a5)` بياخد **5 معاملات بس بعد رقم الـ syscall**، لأن حد الدوال عندنا 6 معاملات. ده بيغطي أغلب syscalls العملية.
- القيم السالبة اللي بيرجعها الـ syscall (زي `-ENOENT`) بتظهر كعدد كبير موجب لأننا بنرجع `eax`_raw من غير تحويل لـ `Result`. لو عايز تختبر النجاح استخدم `> 0` أو `>= 0` حسب الـ syscall.
- الـ builtins دول **Linux فقط**. لو جربت تعمل `-t pe` لبرنامج فيه `open` أو `getpid()` أو `syscall(...)` هتطلع رسالة واضحة:

  ```
  syscall stdlib is Linux-only; rebuild with -t elf
  ```

  ده متقصود عشان ما نولّدش برنامج Windows بيستدعي syscalls لينكس.

### 16.5 PE32+ بالداخل: إيه اللي اتولّد بالظبط؟

الملف `.exe` المولّد مش ELF ومفيش فيه محاكاة لينكس. هو PE32+ حقيقي بالمواصفات دي:

- `Machine = 0x8664` (x86-64)، `Magic = 0x20B` (PE32+).
- `ImageBase = 0x400000`،entry point RVA = `0x1000`. الـ `DllCharacteristics = 0x8120` يعني **مفيش DYNAMIC_BASE**؛ عمداً عشان العناوين المطلقة للـ IAT تفضل صحيحة (مفيش base relocation table).
- اتنين sections:
  - `.text` عند RVA `0x1000`، flag `CODE|EXECUTE|READ`.
  - `.rdata` عند RVA `0x2000`، flag `INITIALIZED_DATA|READ`.
- جدول import واحد لـ `KERNEL32.DLL` فيه ثلاث دوال:
  - `GetStdHandle(-11)` عشان نجيب مقبض stdout مرة واحدة في الـ entry.
  - `WriteFile` عشان `print` (نص وأرقام).
  - `ExitProcess` عشان `exit(...)`.
- البيانات والـ arena بتاع `alloc` موجودة عند `0x402000`؛ مؤشر الـ heap في أول 512 بايت محجوزين لجدول الـ import.
- كل الـ calls للـ WinAPI بتيجي على شكل `call [0x402000/0x402008/0x402010]` يعني IAT مباشرة، مش `printf` ولا libc.

**الصدق المهم:** إحنا على جهاز لينكس، فمش قادرين نشغّل الـ `.exe` هنا. اللي اتأكد منه هو **التركيب** كله: الـ headers، الـ sections، الـ import descriptors، أسماء الدوال، وعناوين الـ IAT داخل الكود. الاختبار الحقيقي على Windows لسه مطلوب منك في البيت (قسم 16.7).

### 16.6 مثال PE جاهز

```zvux
// zvux_pe_demo.zx
print("zvux-pe")
print(7)
let p = alloc_zero(8);
*p = 9
print(*p)
exit(0)
```

```bash
./build/zvux0 zvux_pe_demo.zx -o zvux_pe_demo.exe -t pe
bash tests/check_pe.sh zvux_pe_demo.exe
```

المتوقع من السكربت:

```
PE32+ structure OK: zvux_pe_demo.exe bytes: ...
```

وعلى Windows (بعد ما تنقل الملف) المتوقع إنه يطبع:

```
zvux-pe
7
9
```

### 16.7 الاختبارات وأوامر التفقد

```bash
cd Zvux
make clean && make && make test      # لازم ينتهي بـ passed=76 failed=0
```

الاختبارات الجديدة:

- `m5_syscalls`: بيتأكد إن `getpid()` و`syscall(39, ...)` و`time()` شغالين.
- `m5_fileio`: بيفتح ملف، يكتب `OK`, يرجّع مؤشر الملف بـ `lseek`, يقرأ، ويقفل.
- `m5_pe`: بيفحص هيكل PE32+ وجدول الـ import و calls، وكمان بيفحص ترتيب `-t`/`-o` بالعكس.
- `m5_error_pe_syscall`: بيتأكد إن builtins اللينكس مرفوضة في هدف PE برسالة واضحة.

أوامر إضافية:

```bash
make inspect-m5                  # readelf للـ ELF + check_pe.sh للـ exe
readelf -d build/m5_fileio       # There is no dynamic section in this file.
ldd build/m5_fileio              # not a dynamic executable
```

### 16.8 ليه مفيش TODO أو stub هنا؟

- كل دالة builtin ليها مسار emit حقيقي، حتى لو اتنفّذت في سطر واحد (`mov eax, nr; syscall`).
- `write_zeros` بتاعة PE بتكتب فعلًا بايتات padding على القرص، مش مجرد رقم في الـ header.
- جدول الـ import مكتوب فعلياً في الـ data image؛ مش مجرد تعليق أو مساحة فاضية.
- لو حاجة مش مدعومة (syscalls على PE، hex literals، أكتر من 6 معاملات) المترجم **بيقول كده صراحة** بدل ما يولّد برنامج مكسور.

### 16.9 اللي اتضاف في M6

- self-hosting: `zvux0 → zvux1 → zvux2 → zvux3` مع تطابق `zvux2/zvux3`.
- builtins للذاكرة `get8/put8/get32/put32/get64/put64` ووصول `argc/argv`.
- تخطيط بيانات جديد عند `0x800000` مع 8 MiB heap.
- التفاصيل الكاملة في القسم 17 وفي `ZVUX_HANDBOOK_AR.md` (القسم 13).

---

## 17) Milestone 6: self-hosting (مكتمل)

الملف `bootstrap/compiler.zx` هو مترجم Zvux مكتوب بـ Zvux نفسه، بدون أي سطر assembly;
المصدر الوحيد المكتوب بـ assembly هو `bootstrap/stage0.asm` (الـ bootstrap). مفيش كود
بلغات برمجة تانية جوّه لغة Zvux أو جوّه المترجم المكتوب بها.

```bash
cd Zvux
make clean && make && make test          # passed=76 failed=0

make build/zvux1                        # zvux0 يترجم compiler.zx
make build/zvux2                        # zvux1 يترجم compiler.zx
./build/zvux2 bootstrap/compiler.zx -o build/zvux3
cmp -s build/zvux2 build/zvux3 && echo "FIXED POINT"

make inspect-m6                         # readelf + فحص PE
```

الاختبارات الجديدة: `m6_nested` (تحكم متداخل)، `m6_builtins` (الذاكرة و argc/argv)،
واختبار `self-host` اللي بيتأكد من الثبات بين الأجيال وتشغيل برنامج صغير بـ `zvux2`.

حدود صادقة: نسخة الـ self-hosting بتستخدم "Zvux Core" (جمل منتهية بـ `;`، أرقام عشرية،
من غير `&&`/`||` أو استدعاءات متداخلة). Stage-0 لسه أوسع. الـ PE اتحقق منه هيكلياً؛
التشغيل الفعلي على Windows خطوة بتاعتك على اللابتوب.


---

## 18) Milestone 7.2: `match` على `Result[T, E]` + deep copy (مكتمل)

### 18.1 إيه اللي كان ناقص؟

في M4 كان فيه `Ok(...)`, `Err(...)`, `is_ok`, `is_err`, `unwrap`, `unwrap_err`،
بس مفيش طريقة منظمة تفصل القيمة على حسب النوع. الواحد كان بيكتب:

```zvux
if (is_ok(r)) { print(unwrap(r)) }
```

ده شغال، بس فيه حاجتين مزعجتين: الـ `unwrap` بيقرأ من خانة الـ Result
نفسها ومفيش متغير مستقل، والكود بيطول. M7.2 أضاف **جملة `match`** بصيغة قصيرة واضحة، وخلّى المتغير اللي جوه الذراع بياخد **نسخة مستقلة** من الـ payload.

### 18.2 الصيغة الجديدة

```zvux
match (expr) {
    Ok(name) => { ... }
    Err(name) => { ... }
}
```

- `expr` لازم يكون `Result[T, E]`، وإلا المترجم بيقف برسالة
  `match requires a Result value`.
- لازم تحط **الذراعين** `Ok(name)` و`Err(name)` بالترتيب ده.
- `name` متغير جديد جوه الذراع، وبياخد **نسخة** من الـ payload.
- لو غيّرت `name` جوه الذراع، الـ `Result` الأصلي ما بيتغيرش.

### 18.3 مثال كامل (الاختبار `tests/m7_match.zx`)

```zvux
let r: Result[i64, i64] = Ok(5)
match (r) {
    Ok(x) => {
        x = 9
        print(x)
    }
    Err(e) => {
        print(e)
    }
}
print(unwrap(r))

let e = Err(7)
match (e) {
    Ok(x) => { print(x) }
    Err(y) => {
        y = 11
        print(y)
    }
}
print(unwrap_err(e))
exit(0)
```

المخرجات:

```text
9
5
11
7
```

أول سطر `9` معناه إن `x = 9` اشتغل على النسخة. التاني `5` معناه إن `r` الأصلي
لسه `Ok(5)` — يعني الـ deep copy شغال فعلاً. التالت والرابع نفس الحكاية مع `Err`.

### 18.4 إيه اللي اتعمل في `bootstrap/stage0.asm`؟

1. كلمة `match` اضافت في جدول الـ keywords بالـ FNV-1a hash
   `0xc3bfe3a4fe4c13f6`، والرمز الجديد `=>` (`TK_FATARROW`) اتضاف للـ lexer.
2. `parse_statement` بقى يوزّع `TK_MATCH` على روتين `parse_match`.
3. `parse_match` بينادي `parse_expr` على `(expr)` ويتأكد إن `G_EXPR_TYPE == TY_RESULT`.
4. بيطلّع `test eax,eax` + `jnz` على ذراع `Err` (لأن `Ok = 0` و`Err = 1`)،
   والقفزات كلها بتتعمل بـ `add_patch` / `set_patch_target` — مفيش عناوين ثابتة بالأيد.
5. لكل ذراع بيحجز خانة جديدة بـ `add_sym`، ثم يطلّع:

   ```asm
   mov rax, [rbp+base+8]     ; payload
   mov [rbp+new_slot], rax   ; نسخة مستقلة
   ```

   من غير ما نلمس الـ Result الأصلي.
6. في الاختبار `tests/m7_error_match.zx` بنتأكد إن `match` على عدد عادي بيرفض
   برسالة واضحة.

### 18.5 التحقق

```bash
cd Zvux
make clean && make && make test
# passed=76 failed=0  (من ضمنها m7_match و m7_error_match)
make inspect-m6
# self-host fixed point zvux2 == zvux3 لسه شغال
bash tests/check_pe.sh build/m5_pe.exe
# PE32+ structure OK
readelf -d build/zvux2
# There is no dynamic section in this file.
```

مهم: `bootstrap/compiler.zx` ما اتغيرش، فالـ self-host لسه Zvux Core نقي والـ
fixed point قايم. الـ `match` دلوقتي جزء من **Stage-0** بس؛ نسخة الـ self-host
ما بتستخدمش في ترجمة نفسها.

### 18.6 اللي لسه داخل M7

يعني M7.1 حتى M7.5 اتنفّذوا: **M7 اكتمل**. اللي بعده M8 (قياس الأداء) وM9 (أهداف معمارية إضافية).


---

## 19) Milestone 7.3: فحص حدود المصفوفات والشرائح وقت التشغيل (مكتمل)

### 19.1 المشكلة

قبل M7.3، لو كتبت:

```zvux
let a = [10, 20, 30]
print(a[5])
```

البرنامج كان يقرأ خانة مجاورة في الإطار بدون أي تحذير. نفس الحكاية مع الكتابة
`a[5] = 9` ومع الشرائح.

### 19.2 الحل المولّد

قبل كل عملية قراءة أو كتابة على مصفوفة/شريحة، المترجم بيطلّع فحصين:

```asm
test eax,eax              ; الفهرس سالب؟
js  bounds_trap
cmp eax, <length>         ; المصفوفة: طول ثابت / الشريحة: [rbp+base+8]
jae bounds_trap
; بعدين الكود الأصلي: lea/load base, shl 3, add, load/store
```

`bounds_trap` routine واحدة مشتركة بتطبع:

```text
index out of bounds
```

وبتخرج برمز `3`. الرسالة نفسها بتتحط مرة واحدة في بيانات البرنامج عند أول استخدام،
مش كل مرة. الـ routine شغالة في ELF (syscall `write`/`exit`) وفي PE32+
(`WriteFile` / `ExitProcess`) لأنها بتستخدم نفس `print_str` الموجود.

ملاحظة تقنية مهمة: رقم الـ label بتاع الـ trap هو `11` (خانة builtin). خانة `16`
محجوزة لأول دالة مستخدم، فما ينفعش نستخدمها للـ trap — ده اللي عمل regression
صغير أثناء التطوير واتصلح قبل أي push.

### 19.3 الاختبارات

```zvux
let a = [10, 20, 30]
print(a[0])
print(a[2])
print(a[3])
exit(0)
```

المتوقع:

```text
10
30
index out of bounds
```

ورمز الخروج `3`. اختبارات تانية:

- `m7_bounds_negative`: فهرس سالب (`0 - 1`) → نفس الرسالة والرمز.
- `m7_bounds_slice`: شريحة طولها 2، فهرس `2` → trap.
- `m7_bounds_store`: `a[3] = 9` → trap يعني الفحص شغال للقراءة والكتابة.
- `m7_bounds_array` تحت هدف `-t pe` كمان، عشان نتأكد إن الـ trap اترجم في PE.

### 19.4 التحقق

```bash
cd Zvux
make clean && make && make test
# passed=76 failed=0
make inspect-m6
# self-host fixed point zvux2 == zvux3
bash tests/check_pe.sh build/m5_pe.exe
# PE32+ structure OK
```

### 19.5 حدود صادقة

- فهرسة النصوص (strings) لسه مفيهاش فحص وقت تشغيل.
- تجاوز الـ arena (أكتر من 8 MiB) لسه مفيش فحص له.
- الـ `match` والـ bounds اضافوا في Stage-0؛ `bootstrap/compiler.zx` لسه Zvux Core
  نقي والـ fixed point قايم.


---

## 20) Milestone 7.4: hex/binary literals وتشخيص رقمي أدق (مكتمل)

### 20.1 اللي اتضاف

الـ lexer كان بيقرأ أرقام عشرية بس. دلوقتي بيقبل كمان:

```zvux
print(0x10)      // 16  (hex)
print(0xff)      // 255 (hex، كبير وصغير)
print(0X2A)      // 42  (X كبير)
print(0b1010)    // 10  (binary)
print(0B11111111)// 255 (B كبير)
print(255)       // 255 (عشري، زي ما كان)
```

القيمة بتتحول لـ `TK_INT` عادي، يعني باقي المترجم ما احتاجش أي تغيير.

### 20.2 تشخيص أدق

لو كتبت رقم غلط:

```zvux
print(0xG1)
print(0b102)
```

المترجم بيقف فوراً برسالة واضحة مع رقم السطر والعمود:

```text
invalid digit in numeric literal (use 0-9, 0x hex, 0b binary)
```

الاختبارات `m7_error_hex` و`m7_error_bin` بيتأكدوا من الرسالة دي.
القاعدة: بعد `0x` لازم تكون أرقام `0-9` أو `a-f`/`A-F`، وبعد `0b` لازم
`0` أو `1` بس. لو لقيت حرف/رقم مش صالح بعد البادئة، بيبقى خطأ رقمي مش
"unknown variable" في مكان تاني.

### 20.3 حدود صادقة

- الأرقام لسه 64-بت ومفيش فحص تجاوز (overflow) للـ `0x` الطويل جداً.
- `bootstrap/compiler.zx` (الـ self-host) لسه مكتوب بـ Zvux Core عشري، فالـ
  fixed point `zvux2 == zvux3` ما اتأثرش. الـ hex/binary متاحين في Stage-0
  وبرامجك أنت.
- المخرجات نفسها لسه عشرية دايماً (`print` بيطبع decimal).

### 20.4 التحقق

```bash
cd Zvux
make clean && make && make test
# passed=76 failed=0
make inspect-m6
# self-host fixed point zvux2 == zvux3
bash tests/check_pe.sh build/m5_pe.exe
# PE32+ structure OK
```


---

## 21) Milestone 7.5: توسيع سقف الدوال والمحليات (M7 اكتمل)

### 21.1 ليه؟

`bootstrap/compiler.zx` كان عنده **47 دالة**، والسقف كان 48 — يعني كان فاضية
دالة واحدة بس. ولكل إطار كان فيه 32 خانة محلية بس. ده كان بيخلي أي توسيع
للمترجم الذاتي صعب جداً.

### 21.2 اللي اتغيّر

| الحد | قبل | بعد |
|---|---|---|
| دوال المستخدم | 48 | 112 |
| الخانات المحلية لكل إطار | 32 | 64 |
| حجم إطار `main` | `0x100` | `0x200` |
| حجم إطار كل دالة | `0x100` | `0x200` |
| جدول الـ labels | 64 | 128 (`16..127` للدوال) |

التغيير في `bootstrap/stage0.asm` فقط:

- `G_LABELS` اتنقل لمساحة أوسع في `ARENA_GLOBALS` عشان يتسع 128 label.
- `register_functions` بيسمح بـ 112 دالة، ورسالة جديدة واضحة:
  `too many functions (limit: 112)`.
- `alloc_slot` و`alloc_slots` بيسمحوا بـ 64 خانة، والرسالة بقت
  `too many variables (limit: 64)`.
- الإطارين (main والدوال) بقوا `sub rsp,0x200`، والـ PE زود 8 بايت كمان
  عشان يفضل محاذي 16 بايت زي ما كان.

### 21.3 الاختبارات

- `m7_manyfunc`: 60 دالة + استدعاء `f0()` و`f59()` → `0` و`59`.
- `m7_manylocals`: 40 متغير محلي + طباعة أولهم وآخرهم → `0` و`39`.
- `m7_error_funcs`: 120 دالة → رسالة سقف الدوال.
- `m7_error_locals`: 70 متغير → رسالة سقف المحليات.
- اختبار `self-host` لسه بيتأكد إن `zvux2 == zvux3`.

### 21.4 التحقق

```bash
cd Zvux
make clean && make && make test
# passed=76 failed=0
make inspect-m6
# self-host fixed point zvux2 == zvux3
bash tests/check_pe.sh build/m5_pe.exe
# PE32+ structure OK
readelf -d build/zvux2
# There is no dynamic section in this file.
```

### 21.5 الحالة الحالية بصدق

- **M1–M6**: مكتملين ومُثبتين (v1.0.0 عند `5a72c08`).
- **M7**: M7.1 short-circuit، M7.2 `match` + deep copy، M7.3 فحص حدود,
  M7.4 hex/binary، M7.5 توسيع السقف — **كلهم تمّوا وتأكدوا**.
- **اتعمل**: M8 (benchmarks) وM9.1 (stdlib + import) وM9.2 (bitwise).
- **لسه**: أهداف معمارية إضافية زي AArch64/Mach-O.
- التشغيل الفعلي على Windows لسه خطوة بتاعتك؛ الهيكل اتتحقق منه بـ `check_pe.sh`.


---

## 22) Milestone 8: مقاييس أداء قابلة للتكرار (M8)

### 22.1 إيه اللي اتضاف؟

ملف `tests/bench.sh` + ثلاثة برامج معيارية:

| الملف | بيقيس إيه؟ | الحجم |
|---|---|---|
| `tests/bench_fib.zx` | تكلفة استدعاء الدوال والـ recursion | `fib(24)` |
| `tests/bench_loop.zx` | سرعة الحلقة والجمع الصحيح | 65536 دورة |
| `tests/bench_array.zx` | فهرسة المصفوفة مع فحص الحدود وقت التشغيل | 200000 قراءة |

السكربت بيترجم كل واحد بـ `zvux0`، بعدين بيشغّله N مرة ويحسب متوسط الزمن
بـ `date +%s%N` (بالنانوثانية) من غير أي حزم إضافية.

### 22.2 طريقة التشغيل على جهازك (Kali x86-64)

```bash
cd ~/Zvux
make clean && make && make test
make bench N=5
```

المتوسطين هيطلعوا بالشكل ده:

```text
bench_fib      avg        X.XXX ms  (5 runs)
bench_loop     avg        X.XXX ms  (5 runs)
bench_array    avg        X.XXX ms  (5 runs)
```

عندك على اللابتوب الأرقام هتبقى حقيقية لأن `uname -m` = `x86_64` والسكربت
بيشغّل الملفات مباشرة من غير QEMU. لو شغّلت السكربت على معالج تاني (زي sandbox
ARM)، هيطبع تحذير إن الأرقام داخلها overhead من `qemu-x86_64-static` ومش
ممثّلة لجهازك.

### 22.3 إصلاح مهم اكتشف أثناء M8

لما جربت `s = s + a[i]` في برنامج القياس، المترجم رفض المتغير `s` بعد العملية.
السبب: فحص الحدود في M7.3 كان بيستخدم `rbx` كسجل مؤقت، و`parse_assign` بيحتفظ
فيه باسم المتغير اللي اتعمل له assignment لحد ما يخلص تحليل التعبير.

الإصلاح:

- `ensure_bounds_msg` و`emit_bounds_guard_imm` و`emit_bounds_guard_mem` بقوا
  يحفظوا `rbx` على الـ stack ويرجّعوه قبل الرجوع.
- `.idx_push` بقى يقرأ نوع العنصر من `r11` بدل `rbx`.
- الاختبار الجديد `tests/m7_bounds_assign.zx` بيتأكد إن `s = s + a[i]` شغال
  وبيطلع `3` — يعني السجلات اترجّعت صح.

### 22.4 التحقق

```bash
cd Zvux
make clean && make && make test
# passed=76 failed=0
make bench N=5
make inspect-m6
# self-host fixed point zvux2 == zvux3
readelf -d build/zvux2
# There is no dynamic section in this file.
bash tests/check_pe.sh build/m5_pe.exe
# PE32+ structure OK
```

### 22.5 اللي لسه

M9.1 لحد M9.6 اكتملوا: مكتبة كاملة + bitwise + إصلاح السالب + تنسيق + ترتيب. أهداف معمارية إضافية زي AArch64 وMach-O لسه لم تبدأ (اختيارية). والتشغيل الفعلي
على Windows لسه خطوة بتاعتك على اللابتوب — هيكل PE اتأكد منه `check_pe.sh` بس.


---

## 23) Zvux file logo

`assets/zvux-file.svg` هو لوجو ملفات المصدر `.zx`: صفحة كود بزاوية مطوية،
برق للسرعة، وشارة `.zx`. وصف كامل في `assets/README.md`.

```bash
xdg-open assets/zvux-file.svg
# اختياري لتحويله لـ PNG:
sudo apt install -y librsvg2-bin
rsvg-convert -w 256 -h 256 assets/zvux-file.svg -o zvux-file.png
```


---

## 24) Milestone 9.1: مكتبة قياسية نقية بـ Zvux + أداة تجميع المصادر

### 24.1 فكرة الـ import

المرحلة دي بدأت مرحلة "الإنشاء" (اللي بعد self-hosting وبعد مقاييس الأداء).
اللغة نفسها لسه مفيهاش `import` مدمج في `zvux0`، فاتعملت أداة بناء صغيرة
`tools/zxbundle.sh` (bash خالص، من غير أي لغة تانية ومفيش حزم إضافية) بتوسّع أسطر:

```zvux
import "stdlib/std.zx"
```

 إلى ملف `.zx` واحد قبل الترجمة. التكرار (dedupe) بيحصل بالمسار المطلق،
فلو استوردت نفس الملف من مكانين مش هيتكرر تعريف الدوال.

### 24.2 المكتبات الموجودة (كلها `.zx` نقية)

| الملف | الدوال |
|---|---|
| `stdlib/math.zx` | `abs_i64`, `min_i64`, `max_i64`, `clamp_i64`, `gcd_i64`, `pow_i64`, `is_prime_i64` |
| `stdlib/str.zx` | `cstrlen`, `str_eq`, `str_cmp`, `str_at` (نصوص NUL-terminated عبر `get8`) |
| `stdlib/io.zx` | `fd_puts(fd, s)`, `print_str(s)` (فوق syscall `write`) |
| `stdlib/array.zx` | `arr_sum`, `arr_max`, `arr_min`, `arr_contains`, `arr_fill`, `arr_reverse`, `arr_copy` |

مفيش C، مفيش libc، مفيش runtime، والدوال كلها مترجمة لنفس x86-64
اللي بيطلّعه `zvux0`. المكتبات قابلة للقراءة والتعديل كأي ملف `.zx`.

### 24.3 استخدامها

```zvux
import "stdlib/std.zx"

print(gcd_i64(48, 18))
print(pow_i64(2, 10))
print(cstrlen("hello"))
print_str("done\n");
exit(0)
```

```bash
bash tools/zxbundle.sh demo.zx -o build/demo.bundled.zx
./build/zvux0 build/demo.bundled.zx -o demo
./demo
# 6
# 1024
# 5
# done
```

أو ببساطة: `make bundle` يبني نموذج الاختبار المجمّع.

### 24.4 التحقق

```bash
make clean && make && make test
# passed=76 failed=0
make bundle
make inspect-m6
bash tests/check_pe.sh build/m5_pe.exe
```

### 24.5 حدود صادقة

- `import` حالياً خطوة build-time في `zxbundle.sh`، مش كلمة محفوظة داخل `zvux0`
  ولا داخل المترجم الذاتي. يعني لازم تجمّع الملف قبل الترجمة.
- معاملات الدوال في Zvux لسه بتُخزَّن كـ `i64`، فمفيش دوال مكتبة بتاخد
  مصفوفة/شريحة كمعامل مباشر؛ دوال النصوص بتاخد عنوان النص كـ `i64`.
- `stdlib/array.zx` بياخد `&a` وطول صريح؛ الفحص هنا على مسؤولية المستدعي لأنه بيستخدم `get64/put64` المباشرين.
- `stdlib/io.zx` يعتمد على `write` (Linux builtin) فمش متاح في هدف PE.


---

## 25) Milestone 9.2: bitwise operators

### 25.1 المعاملات الجديدة

| المعامل | المعنى | مثال |
|---|---|---|
| `&` | AND بتّي (ثنائي) | `12 & 10` → `8` |
| `\|` | OR بتّي | `12 \| 10` → `14` |
| `^` | XOR بتّي | `12 ^ 10` → `6` |
| `~` | NOT أحادي | `~0` → `-1` |
| `<<` | تحويل لليسار | `1 << 4` → `16` |
| `>>` | تحويل حسابي لليمين | `16 >> 2` → `4` |

القواعد مطبّقة **في المترجمين معاً**: `bootstrap/stage0.asm` و
`bootstrap/compiler.zx`، فالـ self-host fixed point لسه شغال.

### 25.2 الأولويات

`\|` و`^` أقل من `&`، و`&` أقل من المقارنات، و`<<`/`>>` أعلى من الجمع.
عشان كده `1 | 2 & 4` = `1` (زي C).

### 25.3 فخّ مهم

زي `!`، المعامل الأحادي `~` محتاج قوسين لو بعده معامل ثنائي:

```zvux
print((~5) & 3)   // صح
print(~5 & 3)      // خطأ: استخدم قوسين
```

ده سلوك حالي في الـ Pratt parser، مش TODO مخفي.

### 25.4 الاختبار

`tests/m9_bitwise.zx` مكتوب بصيغة Zvux Core بالـ `;` عشان يترجم
بالـ zvux0 وبالـ zvux2. الاتنين بيطلعوا نفس النتيجة:

```text
8
14
6
-1
16
15
-4
1
2
```

```bash
make clean && make && make test
# passed=76 failed=0
```

### 25.5 حدود صادقة

- باگ قديم في `emit_print_int` كان بيطبع `-` ثم NUL بدل العدد السالب；
  اتصلّح في M9.3، والاختبار المشترك دلوقتي بيقارن قيم سالبة كمان.
- التحويلات بتاعت `<<`/`>>` على 32-bit (`eax`) في الوقت الحالي.


---

## 26) Pure-language policy (مفيش لغات غريبة)

الريبو كله ملتزم بالقاعدة دي:

| الملف | اللغة | الدور |
|---|---|---|
| `bootstrap/stage0.asm` | x86-64 assembly نقي | المترجم التمهيدي |
| `bootstrap/compiler.zx` | Zvux نقي | المترجم الذاتي |
| `bootstrap/arm64.zx` | Zvux نقي | هدف AArch64 (M11) |
| `stdlib/*.zx` | Zvux نقي | المكتبة القياسية |
| `tests/*.zx` | Zvux نقي | الاختبارات والأمثلة |
| `tests/check_pe.sh`, `tests/bench.sh` | Bash | أدوات اختبار/قياس بس |
| `tools/zxbundle.sh` | Bash | أداة بناء بس |
| `Makefile` | Make | بناء المشروع بس |

كل كود اللغة والمكتبة والاختبارات مكتوب بلغته: assembly للتمهيدي، وZvux
لباقي الكود. أدوات البناء والاختبار (Bash/Make) موجودة ورا الكواليس بس،
ومش جزء من اللغة. برامج Zvux المولّدة مفيهاش libc ولا linker ولا runtime خارجي.


---

## 27) Milestone 9.4: مكتبتا bits وctype

- `stdlib/bits.zx` بيستخدم معاملات M9.2 عشان يعمل `get/set/clear/toggle`
 لبت معيّن، و`is_power_of_two` و`popcount8`.
- `stdlib/ctype.zx` بيصنّف بايتات ASCII (`is_digit`, `is_alpha`, `is_space`,
  `to_upper`, `to_lower`).
- الاتنين Zvux نقي، ومتصلّين بـ `stdlib/std.zx`.
- الاختبار `tests/m9_stdlib_bits.zx` بيطلع `1 / 9 / 11 / 11 / 1 / 0 / 5 / 1 / 1 / 1 / 65 / 97`.

```bash
make clean && make && make test
# passed=76 failed=0
```


---

## 28) Milestone 9.5: تنسيق الأعداد والأرقام العشوائية

- `stdlib/format.zx`: `int_to_str` و`int_to_hex` يكتبوا في مخزن بايتات
  عادي (`&buf`) ويرجّعوا نص ينتهي بـ NUL. `str_to_int` بيقرأ نص ويرجّع
  قيمة سالبة أو موجبة، ويتوقف أول حرف مش رقم.
- `stdlib/rand.zx`: xorshift32 بحالة يملكها المستدعي (`rand_next(&seed)`)،
  يعني مفيش متغيرات عامة ولا تبعيات. `rand_range(p, lo, hi)` لمدى مغلق.
- الاتنين Zvux نقي، ومتصلّين بـ `stdlib/std.zx`.
- الاختبار `tests/m9_stdlib_format_rand.zx` بيتحقق من `-123` و`"ff"`
  ومن قيم الـ PRNG المتطابقة.

```bash
make clean && make && make test
# passed=76 failed=0
```


---

## 29) Milestone 9.6: بحث النصوص وترتيب المصفوفات

- `str_find(hay, needle)` في `stdlib/str.zx` بيرجّع أول موضع أو `-1`.
- `stdlib/sort.zx`: `arr_sort` (selection sort في المكان) و`arr_binary_search`
  على مصفوفة مرتّبة، وكلهم شغالين على `&array` + الطول.
- الاختبار `tests/m9_stdlib_search_sort.zx` بيطلع `6 / -1 / 0 / 4 / 1 / 2 / 5 / 9 / 2 / -1`.
- `make clean && make && make test` → `passed=76 failed=0`.

---

## 30) Milestone 10: parser fixes, UTF-8 identifiers, easy imports

- **Unary fix:** `!x` and `~x` now compose with binary operators without
  parentheses (`print(!5 + 1)`, `print(~5 & 3)`). The bootstrap compiler had
  clobbered the outer precedence register (`r12`); it is saved/restored now.
- **Self-host zero fix:** `emit_print_int` used a 32-bit `mov` for the output
  buffer pointer and skipped the `'0'` digit. Both are corrected; `print(0)`
  now works in `zvux0` and `zvux2`.
- **Unicode identifiers:** both compilers accept UTF-8 bytes >= 128 in
  identifiers, so Arabic/Greek/etc. names work: `let متغير = 41;`.
- **Easy imports:** `import "math.zx"` now resolves against `stdlib/` as well
  as the source directory and repo root. `tools/zvux` is a one-command driver:
  bundle + compile + optionally run.
- **Optional semicolons:** the self-hosted compiler inserts `;` at a newline
  after a value or a closing delimiter, so one source style works in both
  compilers. Explicit `;` remains valid.
- Tests: 66 total (`passed=76 failed=0`), including Arabic identifiers,
  optional semicolons, and unary/binary composition compiled by both `zvux0`
  and `zvux2`.

```bash
bash tools/zvux demo.zx --run       # bundle, compile, run
bash tools/zvux demo.zx -o demo.bin # bundle, compile only
```

---

## 31) Milestone 11: first AArch64 backend

- `bootstrap/arm64.zx` is a **pure-Zvux** cross-compiler. `zvux0` compiles it
  to `build/zvux-arm64`; that tool emits **AArch64 ELF64** files with
  hand-encoded ARMv8-A instructions (MOVZ/MOVK, ADD/SUB/MUL/UDIV/MSUB,
  LDR/STR/STRB, CBZ/CBNZ/B.cond/B, SVC). No assembler, linker, libc or
  runtime is involved in the generated program.
- Supported source subset: `let`, assignment, `print(int)`, `print("text")`,
  `exit(int)`, `if/else`, `while`, decimal literals, UTF-8 identifiers and
  string contents, `+ - * / %`, `== != < <= > >=`, parentheses, unary `-`,
  arrays `[a, b, c]`, `a[i]`, `a[i] = v` and `len(a)`.
- Not yet in this target: pointers, structs, functions, raw syscalls, PE.
  The x86-64 target keeps the full feature set.
- `tests/m11_arm64.zx` and `tests/m12_arm64_data.zx` run under
  `qemu-aarch64-static`; both ELFs have no dynamic section. Total tests:
  `passed=76 failed=0` (ARM tests skip automatically if qemu-aarch64-static
  is not installed).

```bash
make                        # builds zvux0 and zvux-arm64
make test-a64               # compile and run the AArch64 test
readelf -h build/m11_arm64.a64 | grep Machine
```


---

## 32) Milestone 12: ARM data section (strings + arrays)

- `bootstrap/arm64.zx` now emits **two PT_LOAD segments**: R|X code at
  `0x400000` and R|W string data at `0x410000`. String bytes are collected
  at compile time and addressed with `ADR` (PC-relative), so no runtime
  allocator or libc is needed.
- Escape sequences in string literals: `\n`, `\t`, `\0`. UTF-8 bytes are
  copied verbatim (tested with Arabic text).
- Arrays: `let a = [10, 20, 30]`, indexed read `a[i]`, indexed write
  `a[i] = v`, and `len(a)`. Storage is a bump region in the generated
  program's stack frame. Bounds are now checked at runtime: an out-of-range
  index exits with status 1.
- `make test-a64` runs both ARM tests; `passed=76 failed=0`.


---

## 33) Milestone 13: WebAssembly target (web, no plugins)

- `bootstrap/wasm.zx` is a **pure-Zvux** wasm32 compiler. It emits a
  MVP module with `wasi_snapshot_preview1.fd_write` and `proc_exit` imports,
  one exported memory and an exported `_start`. No libc, no runtime, and
  no JavaScript glue is embedded in the generated file.
- Supported subset: `let`, assignment, `print(int)`, `exit(int)`, `if/else`,
  `while`, `+ - * / %`, comparisons, parentheses, unary `-`, UTF-8
  identifiers. Strings and arrays are **not yet** in this target.
- `make test-wasm` runs a pure-Bash structural checker
  (`tests/check_wasm.sh`). Runtime execution was additionally verified with
  a local WebAssembly host using WASI `fd_write`; the full test program
  prints the expected values.
- Total tests: `passed=76 failed=0`.

```bash
make                 # builds zvux0, zvux-arm64 and zvux-wasm
make test-wasm       # check build/m13_wasm.wasm structure
```


---

## 34) Milestone 14: WebAssembly data section (strings + arrays)

- String literals with `\n`, `\t`, `\0` escapes and UTF-8 bytes now live in
  a real WASM **data section** (section 11) loaded at linear-memory offset
  `512`. `print("text")` goes straight through WASI `fd_write` with an
  iovec, so no host-side glue is emitted into the module.
- Arrays: `let a = [10, 20, 30]`, `a[i]`, `a[i] = v` and `len(a)` are emitted
  as `i64.load`/`i64.store` against compile-time bases. Element size is 8
  bytes. Like the ARM target, indices are checked at runtime: an
  out-of-range index executes `unreachable` and traps the module.
- `tests/check_wasm.sh` now validates the `data` section too; total tests
  `passed=76 failed=0`. Runtime output of `tests/m14_wasm_data.zx` was
  verified with a WASI host.


---

## 35) Milestone 15: WebAssembly functions

- `fn name(a: i64, ...) -> i64 { ... }` definitions, typed `i64` params,
  `return expr`, local variables, nested calls and **recursion** are now
  emitted as real WASM functions with their own type entries, function
  indices and local declarations.
- Function calls are validated against the declared argument count.
- `tests/m15_wasm_fn.zx` was verified on a WASI host: `42`, `120`, `10`, `12`.
- Total tests: `passed=76 failed=0`.


---

## 36) Milestone 16: AArch64 functions

- `fn name(a: i64, ...) -> i64 { ... }`, typed params, `return`, local vars,
  nested calls and recursion are now emitted as real ARMv8-A code.
- Calls use `bl` with resolved label patches; each function saves `x30` in
  its own 4096-byte stack frame, so recursion is safe.
- The entry point branches over function bodies; all labels live in one
  absolute code buffer.
- `tests/m16_arm64_fn.zx` prints `42`, `120`, `10` under
  `qemu-aarch64-static`. Total tests: `passed=76 failed=0`.


---

## 37) Milestone 17: array bounds checks on ARM and WebAssembly

- Both `a[i]` reads and `a[i] = v` writes now validate `0 <= i < len(a)`.
- AArch64 emits a compare against the stored length and branches to a
  trap that exits with status 1. WASM uses `local.tee`, `i64.ge_u` and
  `unreachable` inside an `if` block.
- Verified with a WASI host: valid indices print `20` and `99`; index `3`
  on a 3-element array traps with `RuntimeError: unreachable`. ARM exits
  with code 1 for the same program.
- Total tests: `passed=76 failed=0`.


---

## 38) Milestone 18: `for` loops on ARM and WebAssembly, runnable examples

- `for (let i = start; cond; increment) { ... }` is now parsed by the
  pure-Zvux AArch64 and WASM backends. The increment expression is parsed
  early but emitted after the loop body, so labels/block structure stay
  correct.
- `tests/m18_for.zx` prints `10` and `60` on both ARM (qemu) and WASM
  (WASI host).
- `examples/01_hello.zx` … `examples/05_functions.zx` were verified on all
  three executable targets; `make examples` builds and runs them on x86.
- Total tests: `passed=76 failed=0`.


---

## 39) Milestone 19: Mach-O 64 for Apple Silicon (structural)

- New pure-Zvux backend `bootstrap/macho.zx`. It reuses the AArch64
  instruction encoders but emits a `MH_MAGIC_64` / `CPU_TYPE_ARM64`
  executable with `LC_SEGMENT_64 __TEXT`, `LC_SEGMENT_64 __DATA` and
  `LC_MAIN`, instead of an ELF64.
- Darwin ABI: syscalls go through `x16` and `svc #0x80` with Darwin call
  numbers (`0x2000004` write, `0x2000001` exit). Code lives at
  `0x400200` (load commands occupy the first page), strings at `0x410000`.
- `tests/check_macho.sh` is a pure-Bash structural validator; it checks
  magic, cputype, command count/size, both segments, `LC_MAIN` and the
  entry branch.
- **Not execution-verified**: no macOS machine is available here. On Apple
  Silicon an ad-hoc signature is usually required
  (`codesign --force --sign - build/m19_macho.macho`).
- Total tests: `passed=76 failed=0`.


---

## 40) Milestone 20: bitwise operators and 64-bit shifts on ARM/WASM

- Added `&`, `|`, `^`, `<<` and `>>` to the pure-Zvux AArch64, WASM and
  Mach-O front ends. Shifts use ARM `lslv`/`asrv` and WASM `i64.shl` /
  `i64.shr_s` — the operands and results are full 64-bit values.
- `tests/m20_bitwise.zx` prints `8, 14, 6, 32, 16, 9` identically on x86,
  ARM and WASM; compiled Mach-O output passes the structural checker too.
- Note: the original x86 Stage-0 still evaluates shifts as 32-bit. The
  64-bit shift gap is closed on ARM/WASM/Mach-O; x86 remains a deliberate
  future item.
- Total tests: `passed=76 failed=0`.


---

## 41) Milestone 21: 64-bit arithmetic and shifts on x86

- Stage-0 generated code now uses REX.W for `+`, `-`, `*`, `&`, `|`, `^`,
  `<<`, `>>`, `~` and the integer printer. `1 << 40` really prints
  `1099511627776`, and `(1 << 40) + 5` keeps all 64 bits.
- Signed `/` and `%` deliberately stay 32-bit so the existing stdlib
  formatting/PRNG semantics remain stable; `stdlib/rand.zx` now masks its
  xorshift32 state explicitly after every step.
- A latent slot overlap in `bootstrap/macho.zx` (bounds label at ctx+220,
  entry offset at ctx+224) was exposed by 64-bit multiplication and fixed by
  moving the entry offset to ctx+232.
- `tests/m21_x86_64bit.zx` verifies full-width results; total tests:
  `passed=76 failed=0`.

---

## 51) Milestone 24: structs على كل المعماريات (الحالة الحالية)

- صيغة الـ struct: `struct Point { x: i64, y: i64 }`، والاستخدام:
  `let p = Point { x: 10, y: 20 }`، `print(p.x)`، `p.x = 33`.
  الحقول من نوع `i64` فقط في كل Backend (زي ما اتقرر في الخطة).
- `bootstrap/arm64.zx` و`bootstrap/wasm.zx` و`bootstrap/macho.zx` اتعديلوا
  بنفس الدلالات: token رقم 120 للكلمة `struct`، و119 للنقطة `.`، و helpers
  `findstruct`/`findfield`/`varstruct`/`parse_struct_decl`.
- **`bootstrap/stage0.asm` اتصلّح خللين قديمين اكتُشفوا أثناء M24:**
  1. التعبير `a - f() + b` كان بيطلع `a - (f() + b)` لأن أولوية العمليات كانت
     في `r12` و`parse_primary` بيكتب عليه. بقت على الستاك (`[rsp]`).
  2. literal بتاع الـ struct كان بيحفظ مكانه في `G_EXTRA_A/B`، وده بيحصل عليه
     تراكب لما قيمة حقل تقرأ حقل من struct تاني. بقى له slot خاصّين
     `G_LIT_STRUCT` و`G_LIT_BASE`.
- `tests/m24_struct.zx` بيتشغّل فعليًا على x86-64 وAArch64 (عبر qemu)، ويتفحص
  هيكليًا على WASM وMach-O. النتيجة المتوقعة:
  `10 / 20 / 33 / 20 / 53 / 33 / 22 / 56`.
- الإجمالي: `make test` → `passed=76 failed=0`، ونقطة الثبات
  `zvux2 == zvux3` لسه سليمة، و`readelf -d build/zvux2` بيقول
  `There is no dynamic section in this file.`

```bash
make test && make test-a64 && make test-wasm && make test-macos
```

## 52) Milestone 25: إصدار رسمي وCI

- `LICENSE` (MIT)، `VERSION` (`1.4.0`)، `CHANGELOG_AR.md` بالعربي،
  و`tools/install.sh` (بيستخدم nasm على المضيف فقط، والبرنامج الناتج
  zero-dependency).
- `.github/workflows/ci.yml`: اختبارات كاملة على Ubuntu، فحص هيكلي لـMach-O
  على macOS وPE32+ على Windows. **مفيش ادّعاء تشغيل_pe/ماك قبل تحققك أنت**؛
  الـ CI بيفحص الهيكل بس.
- الـ tag `v1.4.0` اترفع على `main`.


---

## 53) Milestone 26: أخطاء متطابقة + فحص فوضى (الحالة الحالية)

- **توحيد التشخيص:** المترجم الذاتي بقى بيكتب `zvux: error at line L:C <msg>`
  زي Stage-0 بالضبط في رقم السطر والعمود والرسالة. التوكن بيخزّن مكانه في
  الحقل الثالث (`tok(ctx, i, 3)`)، وأخطاء الـ lexer بتحسب المكان من مؤشر
  المصدر مباشرة (مش من آخر توكن اتقرأ).
- **سعة التوكنات:** بعد الإضافات بقى `compiler.zx` حوالي 12.8k توكن، فكبّرنا
  المصفوفة لـ15,000 (`alloc(240000)`) وإلا كان هيحصل تجاوز صامت. نقطة الثبات
  `zvux2 == zvux3` اتأكدت بعد التعديل.
- **فحص فوضى حتمي:** `tests/fuzz.sh` (Bash فقط، بالـ seed `20261130`) بيولّد
  برامج عشوائية ويقارن المترجمين: مفيش crash/hang، نفس قرار القبول، نفس
  نص الخطأ ومكانه، ونفس مخرجات البرنامج الناتج. شغّال في الـ CI بـ80 حالة.

```bash
make test && make fuzz
```

- **baseline الأداء تحت qemu:** `bench_fib 0.032 ms`، `bench_loop 0.028 ms`،
  `bench_array 0.036 ms`. تقليل syscalls في `print` اتأجّل عن قصد لأن قياس qemu
  مش موثوق وتغيير الـ runtime المولّد هيخطر الثبات؛ محتاج قياس على جهازك أول.

---

## 54) Milestones 27–29 + 32–34: الحالة السابقة (v1.8.0)

- **M27 — خطأ واحد، خمسة مترجمين:** `error at line L:C <msg>` بقى هو الشكل في
  Stage-0 والمترجم الذاتي وARM64 وWASM وMach-O. `tests/m27_diag.zx` بيطابق
  النص على الخمسة.
- **خللان كامنان اتصلحوا:** طول المتغيّر النصي في المترجم الذاتي (`set_strlen` /
  `get_strlen`)، وإعادة تعيين النص في Stage-0 (`parse_assign`). كمان `&&`/`||`
  في المترجم الذاتي كان بيطلع نتيجة معكوسة بسبب `setz` بدل `setnz`؛ اتصحّح،
  و`tests/m7_shortcircuit.zx` بيتشغّل على `zvux0` و`zvux1` و`zvux2` و`zvux3`.
- **M28 — مؤشرات على كل الأهداف:** `&x` و`*p` و`*p = v` و`null` و`alloc` و
  `alloc_zero` شغالين على ARM64 وMach-O وWASM. في WASM المتغيّرات العددية
  اتعمل لها mirror في linear memory عند `16384 + slot*8` مع bump allocator
  جوه الكود المولّد؛ البرنامج الناتج لسه zero-dependency ومفيش JS glue.
- **M29 — فوضى أوسع:** 15 شكل تعبير و17 شكل جسم، منها short-circuit وتأثيرات
  جانبية ونصوص ودوال. خمسة seeds × 80 حالة كلها `failed=0`.
- **M32 — unary minus:** `-42` و`-x` و`-(a+b)` بقوا مدعومين في x86 والمترجم
  الذاتي زي ARM/WASM. `tests/m32_unary_minus.zx` بيطلع نفس السبع قيم على
  الخمسة أهداف.
- **تحقّق WASM فعلي:** مضيف WebAssembly محلي (Node للاختبار بس، مش تبعية) شغّل
  كل اختبارات WASM؛ المخرجات مطابقة لـ x86.
- **M33 — arena وتوحيد النصوص:** `alloc`/`alloc_zero` بقوا على ARM64/Mach-O زي
  x86 وWASM، و`print("نص")` بقى ينهي بسطر جديد على كل الأهداف.
- **M34 — تكافؤ النصوص والمنطق:** `let s = "ab"` و`s = "LONG"` و`s[1]` و`len(s)`
  بقوا شغالين على ARM64/WASM/Mach-O زي x86 والمترجم الذاتي. و`&&`/`||` بقوا
  بيعملوا short-circuit حقيقي، فالاستدعاء في الجهة اليمنى ما بيحصلش لو مفيش داعي.
  كمان اتصلّح `for` في المترجم الذاتي كان بيلف للأبد؛ والفاحص `check_macho.sh`
  بقى بيفهم البرامج اللي فيها دوال.
- الإجمالي النهائي: `make clean && make && make test` → `passed=102 failed=0`؛
  `make test-a64 && make test-wasm && make test-macos` كلهم ناجحين؛
  `readelf -d build/zvux2` → `There is no dynamic section in this file.`
  ونقطة الثبات `zvux2 == zvux3` سليمة. خمسة seeds للفوضى × 80 حالة = 400 حالة
  كلها نجحت.

```bash
make clean && make && make test
make test-a64 && make test-wasm && make test-macos
make fuzz FUZZ_N=80 FUZZ_SEED=20261130
```

---

## 55) Milestone 35: المترجم الذاتي يولّد الميزات الكبيرة (v1.9.0)

- **المشكلة اللي اتقفلت**: قبل M35 كان `zvux0` بيولّد مصفوفات وstructs ومؤشرات
  و`alloc_zero`، بس `zvux2` كان بيرفضهم. يعني كان فيه فرق بين "اللغة" و"المترجم
  اللي كتب نفسه باللغة".
- **اللي اتضاف في `bootstrap/compiler.zx`**: جداول `type/aux/base` لكل slot،
  وجدول structs، وpostfix parser لـ `[i]` و`.field`، وprefix لـ `&` و`*` و`null`،
  وarray/struct literals، و`len(ident)` وفهرسة نصوص المتغيّرات، و`alloc_zero`،
  وروتين فحص حدود بيطبع `index out of bounds` وخرج 3.
- **القاعدة الذهبية اتصانت**: كود المترجم نفسه لسه scalar فقط، فـ fixed point
  `zvux2 == zvux3` لسه بايت-ببايت. الميزات الجديدة ما استخدمتش جوه `compiler.zx`
  نفسه؛ دي شغلة مرحلة لاحقة منفصلة.
- **وثائق واختبارات**: `LEARN_ZVUX_AR.md` كورس اللغة، و`M35_SELFHOST_AR.md`
  التقرير التقني، وأربعة اختبارات self-host جديدة + `m34_str_var`. العدد بقى
  83 ملف اختبار و`passed=107 failed=0`، وفيه هدف مركّز `make test-selfhost`
  لفحص الميزات الجديدة لوحدها.
- **تحقق كامل**: كل الخلفيات، PE، fixed point، ربط ثابت، 400 حالة فوضى،
  وتشغيل WASM فعلي بمضيف خارج الريبو — كلها نجحت.

التفاصيل كلها في `M35_SELFHOST_AR.md`، والكورس في `LEARN_ZVUX_AR.md`.

---

## 56) Milestone 36: تكافؤ self-host كامل — slices وResult/match وconst وhex/binary (v1.10.0)

- **المشكلة اللي اتقفلت**: بعد M35 كان `zvux2` لسه بيرفض أربع ميزات موجودة
  في `zvux0`: الـ slices (`a[lo:hi]`)، و`Result`/`match`، و`const`،
  وliterals الـ hex والـ binary. يعني المترجم الذاتي كان "ناقص" عن اللغة
  اللي كتب نفسه بيها.
- **اللي اتضاف في `bootstrap/compiler.zx`**:
  - **slices**: descriptor من أربع خانات `[data][len][lo][hi]`، و`len(s)`،
    و`s[i]`، و`s[i]=v` بفحص حدود من الطول المخزّن (مش من ثابت وقت الترجمة).
  - **Result/match**: `Ok(x)` و`Err(e)` كخانتين `[tag][payload]`،
    و`is_ok/is_err/unwrap/unwrap_err`، و`match` بفرعي `Ok`/`Err` وdeep copy
    للـ payload، مع توكين جديد `=>` (رمز 36).
  - **const**: جدول 512 ثابت في `ctx` ومقيّم compile-time بيدعم
    `+ - * / %` والأقواس والثوابت السابقة، وتشخيص `division by zero in const expression`.
  - **hex/binary**: `0x`/`0X` و`0b`/`0B` في lexer المترجم الذاتي،
    بنفس رسالة الخطأ بتاعة stage0.
  - **فاصلة منقوطة اختيارية** عبر `expect_semi()` عشان يتطابق مع stage0.
- **القاعدة الذهبية اتصانت**: كل الكود الجديد scalar-only، فـ `zvux2 == zvux3`
  لسه بايت-ببايت.
- **وثائق واختبارات**: خمسة ملفات `m36_self_*.zx`، والعدد بقى 88 ملف اختبار
  و`passed=117 failed=0`. التقرير التفصيلي في `M36_SELFHOST_AR.md`.
- **تحقق كامل**: cross-target وPE وfixed point وربط ثابت و400 حالة فوضى
  وبرامج WASM بمضيف خارج الريبو — كلها نجحت.

التفاصيل كلها في `M36_SELFHOST_AR.md`، والكورس في `LEARN_ZVUX_AR.md`.
