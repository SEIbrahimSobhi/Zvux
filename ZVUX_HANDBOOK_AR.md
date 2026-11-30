# دليل Zvux العربي — النسخة التعليمية الموحّدة (M1–M36، الإصدار v1.10.0)

> هذا الملف هو "الكراسة" اللي طلبتها. اتحدّث بعد M36 وبقى فيه كل حاجة من أول سطر كود لحظة التشغيل على جهازك.
> كل الكلام هنا بالعربي وبتفصيل، ومكتوب عشان تفتحه وتطبّق منه خطوة بخطوة على جهازك.
> آخر ثلاثة أقسام (43 و44 و45) بيلخّصوا اللي حصل من M24 لحد M36 بالأوامر والنتائج.
> لو عايز تتعلم اللغة من الصفر قبل الشرح المعماري، ابدأ بـ `LEARN_ZVUX_AR.md`.
> ولو عايز التقرير التقني لـ M36، افتح `M36_SELFHOST_AR.md`؛ ولو عايز تقرير M35، افتح `M35_SELFHOST_AR.md`.

---

## 0) قبل ما نبدأ: Zvux هو إيه بالظبط؟

**Zvux** لغة برمجة صغيرة وسريعة بتاعة مؤلفها (Hacker Z24). الملفات بتاعتها بتنتهي بـ `.zx`.
الهدف منها إنها تكون:

- **سريعة جداً**: الكود بيترجم لآلة x86-64 مباشرة، مش بايثون ولا JS ولا C.
- **خفيفة جداً**: مفيش libc، مفيش LLVM، مفيش GCC، مفيش linker، مفيش runtime خارجي.
- **سهلة**: الجمل قريبة من C بس أصغر وأوضح.
- **متميزة**: المترجم نفسه مكتوب بـ assembly نقي (`bootstrap/stage0.asm`) وبيطلّع ELF64 أو PE32+ بإيده.

المترجم اسمه **`zvux0`** (Stage-0). هو برنامج لينكس x86-64. بياخد ملف `.zx` وبيطلّع ملف executable.

المراحل الحالية:

| المرحلة | اللي اتضاف | البوابة |
|---|---|---|
| M1 | حساب، أولويات، print، exit، تشخيص | 6 اختبارات |
| M2 | مقارنات، if/else، while/for، fn، recursion | 11 اختبار |
| M3 | نصوص، مصفوفات، شرائح، مؤشرات، structs | 15 اختبار |
| M4 | const، null، arena، Result، تشخيص ملوّن | 22 اختبار |
| M5 | syscall stdlib + هدف PE32+ | 26 اختبار |
| M6 | self-hosting (zvux1/zvux2) + builtins الذاكرة و argc/argv | 29 اختبار |
| M7.1 | `&&`/`||` بـ short-circuit فعلي | 30 اختبار |
| M7.2 | `match` على `Result[T, E]` + deep copy | 32 اختبار |
| M7.3 | فحص حدود المصفوفات/الشرائح وقت التشغيل | 37 اختبار |
| M7.4 | hex/binary literals وتشخيص رقمي أدق | 40 اختبار |
| M7.5 | توسيع سقف الدوال والمحليات | 44 اختبار |
| M8 | مقاييس أداء قابلة للتكرار | 45 اختبار |
| M9.1 | مكتبة قياسية Zvux + أداة import + مساعدات مصفوفات | 47 اختبار |
| M9.2 | bitwise operators في المترجمين | 49 اختبار |
| M9.3 | إصلاح طباعة السالب في self-host | 49 اختبار |
| M9.4 | مكتبتا bits وctype | 50 اختبار |
| M9.5 | تنسيق الأعداد + أرقام عشوائية | 51 اختبار |
| M9.6 | بحث نصوص + ترتيب مصفوفات | 52 اختبار |
| M24 | structs بحقول `i64` على ARM/WASM/Mach-O | 76 اختبار |
| M27–M29 + M32 | تشخيص موحّد، مؤشرات على كل الأهداف، unary minus | 89 اختبار |
| M33 | arena على ARM64/Mach-O وتوحيد `print` للنصوص | 92 اختبار |
| M34 | متغيرات النصوص و`&&`/`||` على كل الخلفيات + إصلاح `for` | 102 اختبار |
| M35 | مصفوفات وstructs ومؤشرات و`alloc_zero` في المترجم الذاتي | 107 اختبار |
| M36 | تكافؤ self-host كامل: slices و`Result`/`match` و`const` وhex/binary | 117 اختبار |

M6 اكتمل: Zvux بقى يترجم نسخته بنفسه (fixed point)، والـ bootstrap لسه assembly نقي. M7.1 وM7.2 وM7.3 وM7.4 وM7.5 اكتملوا كمان: short-circuit و`match` مع deep copy وفحص حدود وقت التشغيل وhex/binary literals وتوسيع سقف المترجم الذاتي. يعني M7 اكتمل، وM8 كمان اتنفّذ (مقاييس أداء)، وM9.1 لحد M9.6 كمان خلصوا.

---

## 1) تجهيز جهازك (Kali Linux x86-64 هو الأسهل)

افتح terminal واكتب بالترتيب:

```bash
sudo apt update
sudo apt install -y git nasm binutils xxd build-essential
uname -m
```

المفروض تطلع `x86_64`. لو طلعت `aarch64` (مثلاً Raspberry أو Mac بـ VM ARM)، هتحتاج كمان:

```bash
sudo apt install -y qemu-user-static
```

بس انتبه: **البرامج اللي بتولّدها Zvux لسه x86-64**. يعني حتى لو المترجم اشتغل على ARM بـ qemu، البرنامج الناتج محتاج آلة x86-64 أو qemu عشان يتشغّل. أحسن حاجة إن جهازك يكون x86-64 زي ما انت متوقع.

### جلب المشروع

```bash
git clone https://github.com/SEIbrahimSobhi/Zvux.git
cd Zvux
```

مفيش token مطلوب لأن الريبو public. التوكن اللي بعته استخدمته للـ push بس، ومتخزّنش في الـ remote.

### البناء والاختبار

```bash
make clean
make
make test
```

لازم ينتهي بـ:

```
----
passed=117 failed=0
```

> الإصدار الحالي `v1.10.0`: struct ومؤشرات وarena شغالين على x86/AArch64/WASM/Mach-O،
> ومتغيرات النصوص و`&&`/`||` بـ short-circuit متطابقة على كل الخلفيات،
> والمترجم الذاتي `zvux2` بقى يولّد كل ميزات `zvux0`: المصفوفات والstructs
> والمؤشرات و`alloc_zero` وslices و`Result`/`match` و`const` وhex/binary.
> فحص الفوضى: `make fuzz` (Bash فقط، حتمي بالـ seed).
> شوف `CHANGELOG_AR.md` و`M36_SELFHOST_AR.md` للتفاصيل.

لو شفت `passed=117 failed=0` يبقى كل حاجة تمام.

---

## 2) أساسيات التشغيل

الصيغة العامة:

```bash
./build/zvux0 FILE.zx -o OUTPUT [-t elf|pe]
```

أمثلة:

```bash
./build/zvux0 tests/m1_arith.zx -o prog
./prog

./build/zvux0 tests/m5_pe.zx -o prog.exe -t pe
bash tests/check_pe.sh prog.exe
```

- لو ما كتبتش `-o`، المترجم هيطلّع `a.out`.
- `-t elf` هو الافتراضي (لينكس).
- `-t pe` بيطلّع `.exe` لـ Windows x86-64.
- ترتيب `-o` و`-t` مش مهم.
- لو كتبت `-t` غلط هتطلع: `unknown target (use elf or pe)`.

---

## 3) أول برنامج (M1)

انشئ ملف `hello.zx`:

```zvux
let a = 7
let b = 5
print(a + b * 2)
exit(0)
```

الترتيب: `*` و`/` و`%` قبل `+` و`-`. النتيجة `17`.

```bash
./build/zvux0 hello.zx -o hello
./hello
```

الـ `print` بيطبع العدد وسطر جديد `\n`. الـ `exit(0)` بيخلي البرنامج يرجع كود 0.

### العمليات الحسابية

```zvux
print(1 + 2 * 3)     // 7
print(10 - 4 - 2)    // 4  (من الشمال لليمين)
print(17 / 5)        // 3  (قسمة صحيحة)
print(17 % 5)        // 2
print(-8 / 3)        // -2
```

### التشخيص الملوّن

لو كتبت حاجة غلط:

```bash
printf 'let = 5\n' > /tmp/bad.zx
./build/zvux0 /tmp/bad.zx -o /tmp/bad.bin
```

هتشوف رسالة حمراء فيها السطر والمكان بالأصفر. لو عايز تشيل الألوان في سكربت:

```bash
./build/zvux0 /tmp/bad.zx -o /tmp/bad.bin 2>&1 | sed -r 's/\x1B\[[0-9;]*[mK]//g'
```

---

## 4) القرار والدوال (M2)

### القيم المنطقية والمقارنات

```zvux
print(true)
print(false)
print(3 > 2)
print(3 == 3)
print(3 != 4)
print(!false)
print(true && false)
print(false || true)
```

> تحديث M7.1: `&&` و`||` دلوقتي **short-circuit**؛ يعني `0 && hit()` ما بيناديش `hit`، و`1 || hit()` كمان ما بيناديش `hit`.
> تحديث M7.2: `match (r) { Ok(x) => { ... } Err(e) => { ... } }` شغال، و`x`/`e` نسخة مستقلة من الـ payload.

### if / else

```zvux
let x = 7
if (x > 5) {
    print(1)
} else {
    print(0)
}
```

### while

```zvux
let i = 0
while (i < 3) {
    print(i)
    i = i + 1
}
```

### for (شكل C)

```zvux
for (let i = 0; i < 3; i = i + 1) {
    print(i)
}
```

### fn و recursion

```zvux
fn fact(n) {
    if (n <= 1) { return 1 }
    return n * fact(n - 1)
}
print(fact(5))      // 120
```

الـ ABI بتاع الدوال الداخلية: المعاملات في `rdi, rsi, rdx, rcx, r8, r9` والرجوع في `eax`. حد المعاملات 6.

---

## 5) النصوص والمصفوفات والمؤشرات والبُنى (M3)

### النصوص

```zvux
print("hello\n")
print("a\tb")
print(len("abcd"))
print("xyz"[1])
```

الـ escapes المدعومة: `\n`, `\t`, `\r`, `\\`, `\"`.

### المصفوفات والشرائح

```zvux
let a = [10, 20, 30]
print(a[0])
print(len(a))
a[1] = 99
print(a[1])

let s = a[0:2]
print(len(s))
print(s[0])
s[0] = 77
print(a[0])
```

الشرائح بتشير لنفس البيانات الأصلية؛ مش نسخة.

### المؤشرات والـ arena

```zvux
let p = alloc(8);
*p = 42
print(*p)
```

> **فخّ مهم جداً:** الـ lexer بيشيل الـ newline، فاكتب `;` بعد `alloc(...)` قبل `*p`. لو كتبت:
>
> ```zvux
> let p = alloc(8)
> *p = 42
> ```
>
> المترجم هيقرأ `*` كعملية ضرب جوه السطر اللي قبله.

### struct

```zvux
struct Point {
    x
    y
}
let p = Point { x: 10, y: 20 }
print(p.x)
p.x = 33
print(p.x)
```

---

## 6) comptime و null و Result (M4)

### const

```zvux
const N = 10
print(N + 4)
```

الـ `const` بيتحسب وقت الترجمة، وممكن يتستخدم في تعبيرات ثابتة.

### null

```zvux
print(null == null)
```

### Arena

```zvux
let p = alloc_zero(16);
*p = 7
print(*p)
```

الـ arena بيزيد بس، مفيش `free`. على x86 الحجم 8 MiB (`p_memsz = 0x800000`)، وعلى ARM64/Mach-O الحجم 1 MiB (منطقة BSS بعد الـ data، `p_memsz > p_filesz`). في WASM المساحة محدودة بـ 512 بايت لكل دالة جوه linear memory. تجاوز arena مش مفحوص وقت التشغيل.

### Result[T, E]

```zvux
let ok = Ok(42)
let bad = Err(7)
print(is_ok(ok))
print(is_err(bad))
print(unwrap(ok))
print(unwrap_err(bad))
```

`Ok=0` و`Err=1` في الوسم الداخلي. الـ Result بياخد خانيتين (tag + payload).

> مفيش deep copy للـ Result، ومفيش generic type checking كامل. الأنواع مدعومة بالـ tags الداخلية.

---

## 7) syscall stdlib على Linux (M5)

كلهم builtins، مش محتاج `fn`. الدول بيعملوا syscall مباشرة في الكود المولّد.

| الدالة | المعنى | مثال |
|---|---|---|
| `write(fd, ptr, len)` | كتابة بايتات | `write(1, "hi", 2)` |
| `read(fd, ptr, len)` | قراءة بايتات | `read(0, &a, 2)` |
| `open(path, flags)` | فتح ملف | `open("x.txt", 577)` |
| `open(path, flags, mode)` | فتح بـ mode صريح | `open("x.txt", 577, 420)` |
| `close(fd)` | إغلاق | `close(fd);` |
| `getpid()` | رقم العملية | `getpid()` |
| `time()` | ثواني Unix (بتعمل `time(NULL)`) | `time()` |
| `syscall(num, a1, a2, a3, a4, a5)` | syscall عام | `syscall(39, 0, 0, 0, 0, 0)` |

مثال كامل:

```zvux
let a = [0, 0];
let fd = open("build/demo.txt", 577)
print(fd > 0)
let n = write(fd, "OK", 2)
print(n)
let z = syscall(8, fd, 0, 0, 0, 0)
print(z)
let r = read(fd, &a, 2)
print(r)
close(fd);
print(a[0])
print(a[1])
exit(0)
```

المتوقع:

```
1
2
0
2
19279
0
```

### قواعد مهمة

- الأرقام العشرية هي الأساس، ومن M7.4 الـ Stage-0 بيقبل `0x` و`0b` كمان. جوّه `compiler.zx` لسه عشري بس.
- `syscall` بياخد 5 معاملات بعد رقم الـ syscall (حد 6 معاملات أصلاً).
- الاستدعاء اللي مرجعه مش مستخدم لازم ينتهي بـ `;`:
  ```zvux
  close(fd);
  print(1)
  ```
- القيم السالبة من الـ syscall بتظهر كعدد كبير موجب (raw `eax`).

---

## 8) هدف Windows PE32+ (M5)

```bash
./build/zvux0 demo.zx -o demo.exe -t pe
bash tests/check_pe.sh demo.exe
```

مثال:

```zvux
print("zvux-pe")
print(7)
let p = alloc_zero(8);
*p = 9
print(*p)
exit(0)
```

داخل الـ `.exe`:

- PE32+، Machine `0x8664`، ImageBase `0x400000`، و`DllCharacteristics=0x8120` (مفيش ASLR عمداً عشان عناوين الـ IAT المطلقة تفضل صحيحة).
- قسمين: `.text` عند RVA `0x1000` و`.rdata` عند RVA `0x2000`.
- جدول import لـ `KERNEL32.DLL` فيه `GetStdHandle` و`WriteFile` و`ExitProcess`.
- مفيش libc ولا CRT ولا linker.

**الصدق:** إحنا اختبرنا التركيب هيكلياً هنا على لينكس. التشغيل الفعلي على Windows لسه خطوة هتعملها انت. الـ builtins بتاعة اللينكس ممنوعة في هدف PE وبيطلع رسالة:

```
syscall stdlib is Linux-only; rebuild with -t elf
```

---

## 9) كل الفخاخ في مكان واحد

1. الـ lexer بيشيل الـ newline → اكتب `;` بعد `alloc(...)`, `&x`, `close(fd)`, وأي استدعاء مرجعه مش مستخدم.
2. الـ Stage-0 بيقبل hex/binary من M7.4؛ الـ self-host لسه عشري.
3. حد المتغيرات 32، حد معاملات الدوال 6.
4. من M7.3 فحص حدود المصفوفات/الشرائح شغال وقت التشغيل (شوف القسم 19).
5. مفيش `free`؛ الـ arena بيزيد بس.
6. `&&` و`||` بقيا short-circuit في M7.1 (شوف القسم 17).
7. مفيش `match` ولا deep copy للـ Result.
8. الـ PE مش قابل للتشغيل على لينكس؛ والـ syscall stdlib مش متاح في PE.

---

## 10) خريطة الملفات في الريبو

| الملف | الوظيفة |
|---|---|
| `bootstrap/stage0.asm` | المترجم التمهيدي (Stage-0) كامل + الـ ELF/PE emitters |
| `bootstrap/compiler.zx` | المترجم مكتوب بـ Zvux نفسه — بيعمل self-hosting |
| `Makefile` | build/test/inspect/inspect-m2..m6 + أهداف `build/zvux1` و`build/zvux2` |
| `README.md` | الشرح المفصّل لكل مرحلة (القسم 16 لـ M5) |
| `ZVUX_HANDBOOK_AR.md` | **هذا الملف** — الدليل العربي الموحّد |
| `tests/*.zx` | أمثلة واختبارات M1–M6 (من ضمنها `m6_nested` و`m6_builtins` و`m6_smoke`) |
| `tests/run.sh` | مشغّل الاختبارات |
| `tests/check_pe.sh` | فاحص هيكل PE32+ (للاختبار بس) |
| `assets/zvux-file.svg` | لوجو ملفات `.zx` (صفحة + برق + شارة الامتداد) |
| `assets/README.md` | شرح اللوجو وطريقة استخدامه |
| `tools/zxbundle.sh` | بيوسّع `import "..."` لملف `.zx` واحد |
| `stdlib/*.zx` | المكتبة القياسية: math / str / io / std |

---

## 11) أوامر التفقد الكاملة

```bash
cd Zvux
make clean && make && make test

make inspect
make inspect-m2
make inspect-m3
make inspect-m4
make inspect-m5
make inspect-m6       # يفحص zvux2 + يعيد فحص PE
```

وللتأكد إن مفيش linkage خارجي:

```bash
./build/zvux0 tests/m4_result.zx -o build/m4_result
readelf -d build/m4_result     # There is no dynamic section in this file.
ldd build/m4_result            # not a dynamic executable
```

ولفحص الـ PE:

```bash
./build/zvux0 tests/m5_pe.zx -o build/m5_pe.exe -t pe
bash tests/check_pe.sh build/m5_pe.exe
```

---

## 12) إيه اللي هتعمله بالظبط على جهازك بعد ما تقرأ هنا؟

1. ثبّت `git nasm binutils xxd` (وزود `qemu-user-static` لو ARM).
2. `git clone https://github.com/SEIbrahimSobhi/Zvux.git && cd Zvux`.
3. `make clean && make && make test` → لازم `passed=76 failed=0`.
4. جرّب `./build/zvux0 tests/m1_arith.zx -o m1 && ./m1`.
5. جرّب `./build/zvux0 tests/m5_fileio.zx -o m5io && ./m5io`.
6. جرّب الميزات الجديدة:
   - `./build/zvux0 tests/m7_match.zx -o mt && ./mt` → `9 / 5 / 11 / 7`.
   - `./build/zvux0 tests/m7_bounds_array.zx -o ba && ./ba` → `10 / 30 / index out of bounds` وكود الخروج `3`.
   - `./build/zvux0 tests/m7_literals.zx -o lit && ./lit` → `16 / 255 / 42 / 10 / 255 / 255`.
7. جرّب `./build/zvux0 tests/m5_pe.zx -o m5.exe -t pe` ثم `bash tests/check_pe.sh m5.exe`.
8. انقل `m5.exe` لجهاز Windows وشغّله؛ المتوقع `zvux-pe / 7 / 9`.
9. جرّب الـ self-hosting: `make build/zvux2` ثم `./build/zvux2 tests/m6_smoke.zx -o smoke && ./smoke` → المخرجات `123` وكود الخروج `7`.
10. قيس الأداء على جهازك: `make bench N=5` (هنا في الـ sandbox الأرقام بـ qemu ومش ممثّلة).
11. جرّب المكتبة: `make bundle` وبعدين `./build/zvux0 build/m9_stdlib.bundled.zx -o stdlib_test && ./stdlib_test`.
12. لو حصل أي fail، ابعتلي سطر الأمر ورسالة الخطأ كما هي.

دلوقتي عندك ملف واحد فيه كل حاجة من أول سطر كود لحظة التشغيل على جهازك، بما فيها الـ self-hosting (القسم 13).


---

## 13) Milestone 6: الـ self-hosting بالتفصيل (مكتمل)

### 13.1 معناها إيه بالظبط؟

معنى self-hosting إن المترجم يقدر يترجم **نصه هو**. عندنا الآن ثلاث نسخ:

| النسخة | اتولّت كيف | الملف |
|---|---|---|
| `zvux0` (Stage-0) | مكتوب بـ assembly نقي واتجمّع بـ `nasm -fbin` | `bootstrap/stage0.asm` → `build/zvux0` |
| `zvux1` | `zvux0` ترجم `bootstrap/compiler.zx` | `build/zvux1` |
| `zvux2` | `zvux1` ترجم نفس الملف | `build/zvux2` |
| `zvux3` | `zvux2` ترجم نفس الملف | `build/zvux3` (بس للتحقق) |

الشرط الذهبي: `zvux2` و`zvux3` **متطابقان بايت ببايت** (`cmp -s`). ده اسمه fixed point،
يعني المترجم وصل لدرجة إنه بيطلع نفس الإخراج لنفس المصدر، فمعندوش "انحراف" بين الأجيال.

### 13.2 إيه اللي اتكتب في `bootstrap/compiler.zx`؟

مترجم كامل بـ Zvux، من غير ولا سطر assembly ولا لغة تانية جوّه الملف:

- lexer وPratt parser وجدول رموز وجدول دوال؛
- مُصدر x86-64 للجمل والتعبيرات والدوال والقفزات؛
- كاتب ELF64 بإيده (نفس تخطيط Stage-0)؛
- روتين `print` مكتوب بـ Zvux ومُولَّد كبايتات؛
- patch table بمدخلات 12 بايت `(offset, label, direct_target)`؛
- builtins: `argc argv get8 put8 get32 put32 get64 put64 alloc write read open close getpid time syscall`.

**قاعدة مهمة للمصدر ده:** جمله لازم تنتهي بـ `;` صريحة ("Zvux Core"). سببها إن الـ lexer
بيشيل الـ newline، فمن غير `;` مش هتعرف تحدد آخر الجملة. كمان الأرقام العشرية هي اللي بيستخدمها الـ self-host (الـ Stage-0 بيقبل hex/binary من M7.4)
(مفيش `0x...`)، ومفيش `&&`/`||`، ومفيش استدعاءات متداخلة جوّه بعض.

> لغة Zvux نفسها ما فيها كود بلغات تانية. `compiler.zx` كله Zvux، و`stage0.asm` كله assembly.
> مفيش بايثون ولا C ولا JS مستخدمين وقت الترجمة؛ بايثون موجود بس في `tests/check_pe.sh` عشان يفحص الهيكل في الاختبارات.

### 13.3 تخطيط البيانات الجديد (اتغير عن M1–M5)

قسم البيانات بقى عند **`0x800000`** (مش `0x401000`) و`p_memsz = 0x800000` يعني **8 MiB heap**:

| الإزاحة داخل البيانات | المعنى |
|---|---|
| `0` | مؤشر الـ bump للـ arena |
| `8` | `argc` |
| `16` | مؤشر `argv` (مصفوفة مؤشرات 64-بت) |
| `24` | أول بايت للنصوص/البيانات |

Entry stub بيتولّد تلقائياً ويحفظ `argc`/`argv` في الإزاحتين 8 و16 قبل ما ينادي `main`،
فـ `argc()` و`argv(i)` شغالين في أي برنامج ELF. تحت هدف PE الاتنين ممنوعين برسالة واضحة.

### 13.4 أوامر الـ self-hosting على Kali x86-64

```bash
cd Zvux
make clean && make && make test        # passed=76 failed=0

# ثلاثة أجيال من المترجم
make build/zvux1                      # zvux0 يترجم compiler.zx
make build/zvux2                      # zvux1 يترجم compiler.zx
./build/zvux2 build/../bootstrap/compiler.zx -o build/zvux3
cmp -s build/zvux2 build/zvux3 && echo "FIXED POINT ✅"

# جرّب المترجم الذاتي بـ zvux2
cat > /tmp/demo.zx <<'EOF'
print(123);
exit(7);
EOF
./build/zvux2 /tmp/demo.zx -o /tmp/demo
/tmp/demo; echo "exit=$?"          # 123 ثم exit=7

make inspect-m6                       # readelf + نفس فحص PE بتاع M5
```

> على جهاز ARM استخدم `qemu-x86_64-static ./build/zvux2 ...` بدل `./build/zvux2 ...`،
> والـ Makefile والاختبارات بيعملوا كده تلقائياً.

### 13.5 اختبارات M6 الجديدة

| الاختبار | بيفحص إيه |
|---|---|
| `m6_nested` | `while` جوّه `while` جوّه `if/else` متداخلة — الناتج `40` |
| `m6_builtins` | `put8/get8` و`put32/get32` و`put64/get64` و`argc/argv` |
| `self-host` | `zvux0→zvux1→zvux2→zvux3`، تطابق `zvux2/zvux3`، وتشغيل `m6_smoke` بـ `zvux2` |

### 13.6 حدود صادقة بعد M6

- الـ self-hosting مقتصر على "Zvux Core" (الجمل المنتهية بـ `;`)؛ Stage-0 لسه أوسع وأقوى.
- من M7.5 سقف Stage-0 بقى 112 دالة و64 خانة محلية لكل إطار (و`compiler.zx` عنده 47 دالة).
- الـ PE الناتج من Stage-0 اتّفحص هيكلياً؛ التشغيل الفعلي على Windows لسه خطوة بتاعتك.
- مفيش `match`، مفيش deep copy للـ Result، مفيش hex literals، مفيش runtime bounds check.
- مفيش TODO أو stub: كل روتين في الملفين بينفّذ شغل حقيقي.

### 13.7 الخلاصة النهائية للتسليم

1. `git clone https://github.com/SEIbrahimSobhi/Zvux.git`
2. `cd Zvux && make clean && make && make test` → `passed=76 failed=0`
3. `make build/zvux2` ثم `cmp -s build/zvux2 build/zvux3` بعد توليع zvux3 → fixed point.
4. `readelf -d build/zvux1` و`readelf -d build/zvux2` → `There is no dynamic section in this file.`
5. افحص PE بـ `bash tests/check_pe.sh build/m5_pe.exe`.
6. أي سؤال أو fail، ابعت سطر الأمر ورسالة الخطأ كما هي من غير تعديل.

---

## 14) لو `make test` ظهر واقف بعد `PASS m5_fileio`

أول 23 اختبار اللي ظهروا قدامك كلهم `PASS`، يعني المترجم واللغة سليمين لحد هنا.
اللي بعد `m5_fileio` مباشرة هو اختبار **PE32+**، وبعده `m6_nested` و`m6_builtins`
والـ self-host. يعني الوقوف - لو حقيقي - بيكون في واحد من دول، مش في حاجة اتكسرت قبل كده.

### 14.1 جرّب كده أولاً (ترتيب مهم)

```bash
# 1) لو الطرفية نفسها مجمدة: اضغط Ctrl+Q ثم Enter
#    (دي حالة نادرة بتحصل بالـ Ctrl+S بالغلط وتسمى XOFF)

# 2) افتح terminal تاني وشوف هل فيه عملية شغالة أصلاً:
ps aux | grep -E 'make|zvux0|check_pe' | grep -v grep
```

لو مفيشprocesses، يبقى الـ `make test` خلص فعلاً وانت بس محتاج تطلع لآخر السطر:

```bash
cd ~/Zvux
make test 2>&1 | tail -12
```

المفروض تشوف آخر سطرين:

```text
----
passed=76 failed=0
```

### 14.2 عزل اختبار PE باليد

```bash
cd ~/Zvux
./build/zvux0 tests/m5_pe.zx -o build/m5_pe.exe -t pe; echo "compile=$?"
bash tests/check_pe.sh build/m5_pe.exe; echo "pe=$?"
./build/zvux0 tests/m5_error_pe_syscall.zx -o /tmp/x.exe -t pe; echo "err=$?"
```

المتوقع:

```text
compile=0
PE32+ structure OK: build/m5_pe.exe bytes: 2560
pe=0
syscall stdlib is Linux-only; rebuild with -t elf
err=1
```

### 14.3 عزل باقي اختبارات M6 باليد

```bash
cd ~/Zvux
./build/zvux0 tests/m6_nested.zx   -o build/n6 && ./build/n6
./build/zvux0 tests/m6_builtins.zx -o build/b6 && ./build/b6
make build/zvux1
make build/zvux2
./build/zvux2 bootstrap/compiler.zx -o build/zvux3
cmp -s build/zvux2 build/zvux3 && echo "FIXED POINT ✅"
```

المتوقع: `40`، ثم `65 / 123456 / 987654321 / 1 / 1`، ثم `FIXED POINT ✅`.

### 14.4 عن جهازك (HP g60 / 4 GB RAM / 500 GB HDD / كالي + ويندوز)

- الجهاز ده **كافي جداً**: المترجم حجمه صغير والاختبارات كلها تنتهي في ثواني.
- 4 جيجا رام و500 جيجا هارد كافيين بكتير؛ المشكلة مش موارد.
- المهم إن `uname -m` يطلع `x86_64`. لو طلع `i386` يبقى لازم `qemu-user-static`.
- كالي جنب ويندوز (dual boot) تمام، بس اختار كالي من قائمة الإقلاع وشتغل من مجلد `~/Zvux`.
- لو حصل تجميد حقيقي، اضغط `Ctrl+C`، ثم ابعتلي:
  1. آخر 5 أسطر قبل التجميد،
  2. ناتج `ps aux | grep -E 'make|zvux0|check_pe'`،
  3. ناتج `uname -m`.

> ملاحظة: الصورة اللي بعتها مش قادر أقرأها هنا؛ انسخ النص بدلها أو اكتب آخر سطر ظاهر.

---

## 15) لو العملية شغالة 88% CPU و52 دقيقة في `m5_pe`

دي مش مشكلة في الرام أو الهارد. HP g60 بـ4 جيجا رام كافي جداً. لو `ps` بيظهر:

```text
./build/zvux0 tests/m5_pe.zx -o build/m5_pe.exe -t pe
```

وضع `R+` وCPU عالي، يبقى فيه **loop حقيقي** جوّه مرحلة PE لازم نحدده بالـ RIP.

### 15.1 وقّف العملية أولاً

```bash
# في الترمينال الواقف:
Ctrl+C

# لو ما استجابش، من terminal تاني:
kill -9 11415 11287 2>/dev/null
```

### 15.2 خد الـ RIP بالظبط (أهم خطوة)

```bash
cd ~/Zvux
sudo apt install -y gdb strace

./build/zvux0 tests/m5_pe.zx -o /tmp/x.exe -t pe & PID=$!
sleep 3
sudo gdb -p $PID -batch \
  -ex 'info registers rip rax rbx rcx rdx rsi rdi r10 r11 r12 r13 r14 r15' \
  -ex 'x/20i $rip'
kill -9 $PID 2>/dev/null
```

ابعتلي ناتج سطر `rip` وأول 10 تعليمات بعده. من الـ RIP نحسب الإزاحة:

```text
offset = rip - 0x400000
```

وبعدين نحدد في أي روتين في `bootstrap/stage0.asm` الـ loop داير.

### 15.3 أو شوف Syscalls بـ strace

```bash
cd ~/Zvux
timeout 10 strace -f -tt -o /tmp/z.strace \
  ./build/zvux0 tests/m5_pe.zx -o /tmp/x.exe -t pe
echo "code=$?"
tail -30 /tmp/z.strace
```

- لو لقيت آلاف أسطر `write(3, ...)` متكررة → الـ loop في كتابة الـ padding.
- لو الملف ما كبرش بعد أول سطرين → الـ loop في الـ parser/codegen قبل الكتابة.

### 15.4 معلومات لازم تبعتها مع النتيجة

```bash
uname -m
free -h
df -h ~/Zvux
ls -lh /tmp/x.exe 2>/dev/null
```


---

## 16) سبب التجميد اللي حصل على كالي (اتصلّح ✅)

اللي ظهر في `gdb` كان واضح جداً:

```text
rip = 0x404563  →  offset 0x4563  →  write_zeros.loop
rax = -28       →  ENOSPC (القرص/الـ tmpfs اتقل)
rcx = 0x404563  →  قفزة/work queue قيمة الـ syscall رجّعها في rcx
/tmp/x.exe = 1.9G
```

**السبب الجذري:** تعليمة `syscall` على x86-64 الحقيقي **بتخرب `rcx` و`r11`**
(بتبعت فيهم عنوان الرجوع والـ flags). الكود القديم في `write_zeros` كان بيستخدم
`rcx` كعداد للـ padding، فبعد أول `write` اتكتب فوق العداد بـ `0x404563` (4.2 مليون)،
ودار 4 مليون مرة يكتب 4096 بايت لكل مرة → ملف ضخم لحد ما الـ tmpfs امتلأ.

> ليه ما ظهرش في بيئة التطوير؟ لأن `qemu-x86_64-static` بيحافظ على `rcx` بعد الـ syscall،
> فالاختبار كان بيفوت من غير ما يكشف العيب. على CPU حقيقي (زي جهازك) العيب بيظهر فوراً.

### 16.1 الإصلاح

في `bootstrap/stage0.asm`:

1. العداد بقى في `r8` (الـ syscall بيحافظ عليه)، مع `push r8 / pop r8` عشان الـ caller ما يتأثرش.
2. اتضف فحص لنتيجة الـ write:
   ```asm
   syscall
   cmp rax, -4095
   ja .write_failed
   sub r8, r14
   ```
3. لو الـ write فشل، المترجم بيفحص ويقول:
   ```text
   write failed while padding output
   ```
   بدل ما يلف إلى الأبد.
4. `tests/run.sh` بقى كل أمر Compile/RUN محاط بـ `timeout 60` / `timeout 10`،
   فأي regression في المستقبل هيطلع `FAIL` في ثانية مش 52 دقيقة.

### 16.2 التحقق اللي اتعمل

```bash
make clean && make && make test        # passed=76 failed=0
```

وعملنا محاكاة لتخريب `rcx` زي اللي بيحصل على CPU حقيقي:

```text
simulated rcx clobber → PE compile OK → 2560 bytes → check_pe.sh OK
simulated ENOSPC (-28) → diagnostic: write failed while padding output
```

يعني الإصلاح اتختبر في الحالتين: الحالة العادية، وحالة الـ CPU الحقيقي، وحالة فشل الكتابة.

### 16.3 نظّف جهازك قبل إعادة الاختبار

الملف اللي اتكون قبل الإصلاح كبير جداً وواخد مساحة من الـ RAM (لأن `/tmp` غالباً tmpfs):

```bash
rm -f /tmp/x.exe /tmp/z.strace /tmp/pe_fail.exe
df -h /tmp
free -h
```

بعدين:

```bash
cd ~/Zvux
git pull
make clean && make && make test
```

المتوقع بقى بسرعة:

```text
PASS m5_pe -> PE32+ headers, imports, Win64 calls and -t/-o order verified
----
passed=76 failed=0
```

---

## 17) M7.1: `&&` و`||` بـ short-circuit فعلي ✅

### 17.1 المشكلة اللي كانت موجودة

في M2 كان المترجم بيحسب الطرفين دايماً. يعني:

```zvux
print(0 && (10 / 0))
```

كان ممكن يموت بـ division by zero رغم إن الإجابة المفروض 0. وكمان `0 && hit()` كان بينادي `hit` بلا داعي.

### 17.2 اللي اتغيّر في `bootstrap/stage0.asm`

في `parse_expr`، روتينين `.oror` و`.andand` ما بقوش بيحسبوا الrhs قبل ما يشوفوا نتيجة الـ lhs. المولّد دلوقتي بيطلع كود زي ده:

```asm
; ||
test eax,eax
jnz true_label
<كود الطرف الأيمن>
test eax,eax
setnz al
movzx eax,al
jmp end
true_label:
mov eax,1
end:

; &&
test eax,eax
jz false_label
<كود الطرف الأيمن>
test eax,eax
setnz al
movzx eax,al
jmp end
false_label:
xor eax,eax
end:
```

القفزات اتعملت بـ `add_patch` / `set_patch_target`، يعني مفيش أرقام عناوين مكتوبة بالأيد (no magic offsets).

### 17.3 الاختبار الجديد `tests/m7_shortcircuit.zx`

```zvux
fn hit() -> i64 {
    print(99)
    return 1
}

print(0 && hit())
print(1 || hit())
print(1 && hit())
print(0 || hit())
print(0 && (10 / 0))
print(1 || (10 / 0))
exit(0)
```

المخرجات المتوقعة بالترتيب:

```text
0
1
99
1
99
1
0
1
```

لو short-circuit مش شغال، أول سطرين هيطلعوا `99` قبل الرقم، أو البرنامج هيقع في `10 / 0`.

### 17.4 التحقق

```bash
make clean && make && make test
# passed=30 failed=0
make inspect-m6
# self-host fixed point لسه شغال
bash tests/check_pe.sh build/m5_pe.exe
# PE32+ structure OK
```

مهم: الـ self-hosting نفسه ما اتغيرش؛ `bootstrap/compiler.zx` لسه Zvux Core نقي، والـ fixed point `zvux2 == zvux3` لسه قايم.

### 17.5 اللي اتنفّذ من M7 بعد M7.1

M7.2 اتعمل واتشرح بالتفصيل في القسم 18. اللي لسه:

يعني M7.1 لحد M7.5 اتعملوا: **M7 اكتمل**. اللي بعده M8 (قياس الأداء) وM9 (أهداف معمارية إضافية).


---

## 18) M7.2: `match` على `Result[T, E]` + deep copy ✅

### 18.1 ليه محتاجين `match`؟

الـ `Result` اتضاف في M4، لكن طريقة استخراجه كانت `if (is_ok(r)) { unwrap(r) }`.
دي شغالة بس فيها مشكلتين:

1. الكود بيطول، و`unwrap` بيرجّع نفس الخانة مش نسخة، فأي تعديل عليها بيوصل للأصل.
2. مفيش فصل واضح بين حالة النجاح وحالة الخطأ زي اللغات الحديثة.

M7.2 حلّ المشكلتين: أضاف **جملة `match`**، وخلّى المتغير جوه الذراع ياخد **نسخة مستقلة**.

### 18.2 الصيغة بالظبط

```zvux
match (expr) {
    Ok(name) => { ... }
    Err(name) => { ... }
}
```

القواعد:

- `expr` لازم يكون `Result[T, E]`. لو كتبت `match (5)` المترجم هيقف ويقول:
  `match requires a Result value`.
- لازم تكتب الذراعين اتنين: `Ok(name)` وبعده `Err(name)`.
- `=>` معناها "ادخل الذراع". الرمز ده اضاف للـ lexer كـ token جديد.
- `name` متغير جديد. لو غيّرته، الأصل ما بيتغيرش (deep copy).
- الـ Result الأصلي يفضل زي ما هو بعد الـ `match`.

### 18.3 المثال الكامل من الاختبار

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

شغّله:

```bash
./build/zvux0 tests/m7_match.zx -o build/m7_match.bin
./build/m7_match.bin
```

المتوقع:

```text
9
5
11
7
```

السطر الأول `9` معناه إن `x = 9` اشتغل على النسخة. السطر التاني `5` معناه إن
`r` لسه `Ok(5)`. كده الـ deep copy اتأكد. في حالة `Err` كمان: `y = 11` طلع `11`
و`unwrap_err(e)` طلع `7`.

### 18.4 جوّه المترجم: إيه اللي حصل بالظبط؟

كل التغيير في `bootstrap/stage0.asm`، من غير أي ملف runtime أو مكتبة:

1. الـ lexer عرّف كلمة `match` (FNV-1a hash: `0xc3bfe3a4fe4c13f6`) والرمز `=>`
   (`TK_FATARROW`). قبل كده `=>` كان هيقرأ كـ `=` وبعده `>`، دلوقتي بقى token واحد.
2. `parse_statement` بقى يعرف `TK_MATCH` ويروّح لروتين `parse_match`.
3. `parse_match` بيقرأ `(expr)` ويتأكد إن نوعها `TY_RESULT` قبل ما يطلّع أي كود.
4. لأن `Ok = 0` و`Err = 1`، الكود المولّد بيعمل:

   ```asm
   ; بعد ما eax == tag
   test eax,eax
   jnz err_label
   ; هنا ذراع Ok
   jmp end_label
   err_label:
   ; هنا ذراع Err
   end_label:
   ```

   والقفزات مترقّعة بـ `add_patch` / `set_patch_target`، يعني مفيش رقم عنوان
   مكتوب بالأيد (no magic offsets) — زي باقي المترجم.
5. في بداية كل ذراع بيحجز خانة جديدة بـ `add_sym` ويطلّع:

   ```asm
   mov rax, [rbp+base+8]      ; خذ الـ payload
   mov [rbp+new_slot], rax    ; انسخه في المتغير الجديد
   ```

   دي هي الـ deep copy: المتغير الجديد خانته لوحده، مش مؤشر على خانة الـ Result.
6. الاختبار السلبي `tests/m7_error_match.zx` بيتأكد إن استخدام `match` على عدد
   عادي بيرفض برسالة واضحة.

### 18.5 حدود صادقة

- الـ payload حالياً عدد صحيح 32-بت (زي باقي `Result` في M4). المؤشرات والـ
  nested Result محتاجين امتداد.
- الـ `match` لازم فيه ذراعين؛ مفيش `_ =>` wildcard لسه.
- المتغيرات جوه الذراعين بتتحفظ في إطار الدالة زي باقي المتغيرات (مفيش block scoping
  مستقل لسه)، بس كل ذراع بياخد اسم وخانة جديدة.
- الـ `match` اضاف في **Stage-0** بس. `bootstrap/compiler.zx` لسه Zvux Core نقي،
  فالـ fixed point `zvux2 == zvux3` ما اتكسرش.

### 18.6 التحقق الكامل

```bash
cd Zvux
make clean && make && make test
# passed=76 failed=0
make inspect-m6
# self-host fixed point zvux2 == zvux3
bash tests/check_pe.sh build/m5_pe.exe
# PE32+ structure OK: build/m5_pe.exe bytes: 2560
readelf -d build/zvux2
# There is no dynamic section in this file.
```

لو `make test` طلع `passed=76 failed=0` يبقى M7.1 لحد M7.5 تمام، والـ self-host
والـ PE لسه زي ما كانوا.


---

## 19) M7.3: فحص حدود المصفوفات والشرائح وقت التشغيل ✅

### 19.1 المشكلة اللي كانت موجودة

قبل M7.3، لو كتبت:

```zvux
let a = [10, 20, 30]
print(a[5])
```

ما كانش فيه أي فحص. البرنامج كان بيحسب العنوان `base + 5*8` ويقرأ خانة من
الإطار، حتى لو برا المصفوفة. نفس الكلام كان ينطبق على `a[5] = 9` وعلى الشرائح.

### 19.2 إيه اللي اتضاف؟

في `bootstrap/stage0.asm`، قبل أي `a[i]` (قراءة أو كتابة) بقينا نطلّع الفحص ده:

```asm
test eax,eax               ; eax = الفهرس
js  bounds_trap            ; سالب؟ روح للtrap
cmp eax, <length>          ; مصفوفة: طولها من الـ symbol / شريحة: [rbp+base+8]
jae bounds_trap            ; أكبر من أو يساوي الطول؟ روح للtrap
```

يعني الفهرس المسموح هو `0 .. length-1` بس.

### 19.3 رسالة الخطأ والخروج

فيه routine واحدة مشتركة اسمها `bounds_trap` (الـ label رقم `11`، لأن `16..63`
محجوزة لأسماء الدوال). الـ routine:

1. بتطبع `index out of bounds` باستخدام `print_str` نفسه اللي بيطبع النصوص.
2. بتخرج بالكود `3` عن طريق `exit` في لينكس أو `ExitProcess` في PE32+.

الرسالة نفسها اتحطت في بيانات البرنامج مرة واحدة بس عند أول استخدام (lazy)،
مش كل ما نكتب فحص. وده بيشتغل في ELF والـ PE من غير أي runtime خارجي.

### 19.4 أمثلة عملية

```zvux
let a = [10, 20, 30]
print(a[0])
print(a[2])
print(a[3])
exit(0)
```

شغّله:

```bash
./build/zvux0 tests/m7_bounds_array.zx -o build/m7_bounds_array.bin
./build/m7_bounds_array.bin; echo $?
```

المتوقع:

```text
10
30
index out of bounds
```

ورمز الخروج `3`.

فهرس سالب:

```zvux
let a = [10, 20, 30]
let i = 0 - 1
print(a[i])
exit(0)
```

المتوقع: `index out of bounds` والرمز `3`. (لاحظ إن `-1` كـ unary مش مدعوم،
بنكتب `0 - 1` زي باقي الاختبارات.)

شريحة:

```zvux
let a = [10, 20, 30, 40]
let s = a[1:3]
print(len(s))
print(s[0])
print(s[2])
exit(0)
```

المتوقع:

```text
2
20
index out of bounds
```

والكتابة كمان محمية:

```zvux
let a = [1, 2, 3]
a[3] = 9
print(a[0])
exit(0)
```

المتوقع: `index out of bounds` والرمز `3` قبل أي طباعة.

### 19.5 جوّه المترجم

- خطوة القراءة والكتابة كانوا بيخزّنوا معلومات العنصر في `G_EXTRA_A/B/C` قبل
  `parse_expr`. دلوقتي كمان بنحطهم على الـ stack ونرجّعهم بعده، عشان أي
  expression مركّب جوّه `[...]` ما يبوّظش الطول.
- الفحص بيعتمد على `add_patch` / `set_label` زي باقي القفزات، مفيش عناوين
  مكتوبة بالأيد.
- اختبار `expect_pe m7_bounds_array` بيتأكد إن الـ trap اترجم في PE كمان.

### 19.6 حدود صادقة

- فهرسة النصوص (`"abc"[5]`) لسه مفيهاش فحص وقت تشغيل.
- تجاوز الـ 8 MiB للـ arena لسه مفيش فحص له.
- الـ `match` والـ bounds اضافوا في Stage-0 بس؛ الـ self-host لسه Zvux Core،
  والـ fixed point `zvux2 == zvux3` ما اتكسرش.

### 19.7 التحقق الكامل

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

## 20) M7.4: hex/binary literals وتشخيص رقمي أدق ✅

### 20.1 المشكلة

قبل M7.4 كان الـ lexer بيقبل أرقام عشرية بس. لو حطيت `0x241` كان هيقرأ `0`
وبعده اسم `x241`، وده بيطلع خطأ غلط أو قيمة غلط.

### 20.2 الحل

الـ lexer دلوقتي بيشوف البادئة قبل ما يقرأ الأرقام:

- `0x` أو `0X` → أرقام `0-9` و`a-f`/`A-F`، أساس 16.
- `0b` أو `0B` → `0` أو `1` بس، أساس 2.
- غير كده → عشري زي أول ما كان.

مثال شغال (`tests/m7_literals.zx`):

```zvux
print(0x10)
print(0xff)
print(0X2A)
print(0b1010)
print(0B11111111)
print(255)
exit(0)
```

المتوقع:

```text
16
255
42
10
255
255
```

القيمة الناتجة بتتحول لـ `TK_INT` عادي، يعني باقي المترجم (الحساب، `const`،
المصفوفات، الـ `match`) شغال معاها من غير تغيير.

### 20.3 تشخيص أدق

لو حطيت رقم غلط:

```zvux
print(0xG1)
print(0b102)
```

المترجم بيقف برسالة واضحة:

```text
invalid digit in numeric literal (use 0-9, 0x hex, 0b binary)
```

ومعها رقم السطر والعمود (زي باقي أخطاء Zvux). قبل كده كان ممكن يطلع
`unknown variable: x241` أو `unexpected token`، وده كان مضلل.

الاختبارات: `m7_literals` (القيم) + `m7_error_hex` و`m7_error_bin` (الرسالة).

### 20.4 حدود صادقة

- مفيش فحص overflow للأرقام الطويلة جداً.
- `bootstrap/compiler.zx` لسه Zvux Core عشري، والـ fixed point `zvux2 == zvux3`
  ما اتكسرش. الـ hex/binary متاحين في Stage-0 وبرامجك.
- `print` بيطبع decimal دايماً حتى لو كتبت القيمة بالـ hex.
- الـ lexer بيرفض أي حرف/رقم ملاصق للبادئة بعد ما يقرأ أرقام صحيحة، عشان
  `0x10g` ما يفضلش نصين.

### 20.5 التحقق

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

## 21) M7.5: توسيع سقف الدوال والمحليات ✅ (M7 اكتمل)

### 21.1 المشكلة

الـ `bootstrap/compiler.zx` كان فيه **47 دالة** والسقف 48 — يعني فاضية دالة
واحدة بس. وكل إطار كان سماحته 32 متغير محلي. أي إضافة للمترجم الذاتي كانت
هتقف فوراً برسالة `too many functions` أو `too many variables`.

### 21.2 الأرقام الجديدة

| الحد | قبل | بعد |
|---|---|---|
| دوال المستخدم | 48 | 112 |
| المحليات لكل إطار | 32 | 64 |
| `sub rsp` في `main` | `0x100` | `0x200` |
| `sub rsp` في كل دالة | `0x100` | `0x200` |
| جدول الـ labels | 64 | 128 |

اللي اتغير في `bootstrap/stage0.asm`:

1. `G_LABELS` اتنقل لمنطقة أوسع في `ARENA_GLOBALS` (من 64 لـ 128 label).
   الدوال بتاخد Labels من `16` لـ `127`.
2. `register_functions` بيقبل 112 دالة، ولو زادت بيقول:
   `too many functions (limit: 112)`.
3. `alloc_slot` و`alloc_slots` بيقبلوا 64 خانة، ولو زادت بيقولوا:
   `too many variables (limit: 64)`.
4. الإطارين بقوا `sub rsp,0x200` = 512 بايت = 64 خانة × 8 بايت.
   في PE اضفنا 8 بايت زيادة (`0x208`) عشان تفضل المحاذاة 16 بايت زي ما كانت.

### 21.3 الاختبارات

```zvux
// م7_مني فانكشن: 60 دالة
fn f0() -> i64 { return 0 }
...
fn f59() -> i64 { return 59 }
print(f0())
print(f59())
exit(0)
```

المتوقع: `0` ثم `59`. وده بيأكد إننا عدّينا سقف الـ 48 القديم.

```zvux
// m7_manylocals: 40 متغير
let v0 = 0
...
let v39 = 39
print(v0)
print(v39)
exit(0)
```

المتوقع: `0` ثم `39` — يعني عدّينا سقف الـ 32 القديم.

ولو زادت عن الحد بنجيب رسالة واضحة:

- `m7_error_funcs` (120 دالة) → `too many functions (limit: 112)`
- `m7_error_locals` (70 متغير) → `too many variables (limit: 64)`

### 21.4 التحقق

```bash
cd Zvux
make clean && make && make test
# passed=76 failed=0
make inspect-m6
# self-host fixed point zvux2 == zvux3
bash tests/check_pe.sh build/m5_pe.exe
# PE32+ structure OK: build/m5_pe.exe bytes: 2560
readelf -d build/zvux2
# There is no dynamic section in this file.
```

### 21.5 الحالة بصدق

- **M1–M6**: تمّوا، وv1.0.0 معلّم عند `5a72c08`.
- **M7**: M7.1 short-circuit، M7.2 match + deep copy، M7.3 فحص حدود،
  M7.4 hex/binary، M7.5 توسيع السقف — **M7 كامل**.
- **M8**: اتنفّذ — عندك `make bench N=5` لقياس الأداء على جهازك.
- **M9.1/M9.2**: خلصوا (مكتبة + Bitwise).
- **M9.3**: خلص (إصلاح طباعة السالب).
- **M9.4**: خلص (bits وctype).
- **M9.5**: خلص (تنسيق + عشوائي).
- **M9.6**: خلص (بحث وترتيب).
- **M9.7+**: لسه (أهداف معمارية إضافية اختيارية).
- التشغيل على Windows لسه خطوة بتاعتك؛ الـ PE اتتحقق هيكلياً بـ `check_pe.sh`.


---

## 22) M8: مقاييس أداء قابلة للتكرار ✅

### 22.1 الفكرة

الهدف من Zvux إنه "سريع جداً"، فمحتاجين طريقة نثبت بيها الكلام ده بدل ما
نقوله بس. M8 أضاف `tests/bench.sh`: سكربت bash بسيط (بدون أي حزمة زي `hyperfine`)
بيترجم ثلاثة برامج ويشغّلهم عدة مرات ويحسب المتوسط.

### 22.2 البرامج الثلاثة

| الملف | بيقيس | المتوقع |
|---|---|---|
| `tests/bench_fib.zx` | recursion واستدعاء الدوال | `46368` |
| `tests/bench_loop.zx` | حلقة `for` وجمع صحيح | `2147450880` |
| `tests/bench_array.zx` | فهرسة مصفوفة مع فحص الحدود | `900000` |

مثال من `bench_array.zx`:

```zvux
let a = [1, 2, 3, 4, 5, 6, 7, 8]
let s = 0
for (let i = 0; i < 200000; i = i + 1) {
    s = s + a[i % 8]
}
print(s)
exit(0)
```

الـ 200000 قراءة دول بيمروا على فحص الحدود اللي اتنفّذ في M7.3، فالرقم
بيقولك تكلفة الأمان وقت التشغيل فعلياً على جهازك.

### 22.3 التشغيل على Kali

```bash
cd ~/Zvux
make clean && make && make test
make bench N=5
```

السكربت بيطبع تحذير لو المعالج مش x86-64 (زي sandbox ARM هنا)، لأن الوقت
هيطلع شامل لـ qemu-user. عندك انت `uname -m` = `x86_64` فالأرقام هتبقى
حقيقية. زود `N` لو عايز متوسط أهدى.

### 22.4 إصلاح regression اكتشف هنا

أثناء تجربة `s = s + a[i]` طلع خطأ `unknown variable` للمتغير `s`. السبب:
`parse_assign` بيحفظ اسم المتغير اليسار في `rbx` لحد ما يخلص تحليل التعبير،
وفحوص M7.3 كانوا بيستخدموا `rbx` مؤقتاً. حصل تضارب.

اتصلح كذا:

1. `ensure_bounds_msg` و`emit_bounds_guard_imm` و`emit_bounds_guard_mem`
   بيحفظوا `rbx` على الـ stack ويرجّعوه.
2. `.idx_push` بيقرأ نوع العنصر من `r11` بدل ما يقرأ من `rbx`.
3. الاختبار `tests/m7_bounds_assign.zx` اتضاف وبيتأكد إن النتيجة `3`.

الاختبار الكامل بقى `passed=76 failed=0` والـ self-host لسه fixed point.

### 22.5 التحقق

```bash
cd Zvux
make clean && make && make test
# passed=76 failed=0
make bench N=5
make inspect-m6
# self-host fixed point zvux2 == zvux3
bash tests/check_pe.sh build/m5_pe.exe
# PE32+ structure OK
readelf -d build/zvux2
# There is no dynamic section in this file.
```

### 22.6 اللي لسه

M9.1 وM9.2 خلصوا. أهداف معمارية إضافية (AArch64/Mach-O) لسه. والتشغيل الحقيقي على Windows خطوة بتاعتك؛
الـ PE اتأكد هيكلياً بـ `check_pe.sh`، مش بتشغيل فعلي على Windows من هنا.


---

## 23) لوجوZvux لملفات `.zx`

لوجو الملف اتضاف في `assets/zvux-file.svg`. التصميم:

- **صفحة** بزاوية مطوية في أعلى اليمين → ملف مصدر.
- **برق** في النص → سرعة Zvux.
- **شارة `.zx`** تحت → امتداد اللغة.
- الخلفية داكنة والألوان أخضر/سماوي → هوية مميزة وسريعة.

```bash
# افتحه مباشرة من المتصفح أو من مدير الملفات
xdg-open assets/zvux-file.svg
```

لو عايز تحوّله لـ PNG أو ICO على جهازك:

```bash
sudo apt install -y librsvg2-bin
rsvg-convert -w 256 -h 256 assets/zvux-file.svg -o zvux-file.png
```

الصورة اللي بعتها (`1795964388383.jpg`) مقدرتش أقرأها هنا لأن الموديل مش بيدعم صور.
لو كانت فكرة لوجو معيّنة، اكتبلي وصفها وأعدّل الـ SVG على مقاسك.


---

## 24) M9.1: المكتبة القياسية وImport بالتفصيل ✅

### 24.1 إحنا دلوقتي في "وضع الإنشاء"

اتفقنا إن المرحلة الحالية هي إننا نكمّل اللغة بكل حاجة تخصّها قبل ما نبدأ
التطوير التواصلي. أول خطوة في الموضوع ده هي المكتبات. اللغة نفسها عندها
builtins للنظام (زي `write` و`get8`) بس مفيش ملفات مكتبة قابلة لإعادة الاستخدام.

### 24.2 إزاي الـ import شغال

كتبت أداة `tools/zxbundle.sh` — bash خالص، من غير أي لغة تانية ولا حزم:

```zvux
import "stdlib/std.zx"
```

الأداة تقرأ السطر ده وتحط مكانّه محتوى الملف، وتكرر ده بشكل recursive.
لو نفس الملف اتستورد أكتر من مرة، بتتسجّل مرة واحدة بس (منع تكرار تعريف الدوال).
بعدين الترجمة العادية: `bash tools/zxbundle.sh demo.zx -o build/demo.bundled.zx`
ثم `./build/zvux0 build/demo.bundled.zx -o demo`.

### 24.3 إيه الموجود في المكتبة

| الملف | الدوال | إيه بيعملوا؟ |
|---|---|---|
| `stdlib/math.zx` | `abs_i64`, `min_i64`, `max_i64`, `clamp_i64`, `gcd_i64`, `pow_i64`, `is_prime_i64` | حسابات صحيحة |
| `stdlib/str.zx` | `cstrlen`, `str_eq`, `str_cmp`, `str_at` | نصوص تنتهي بـ NUL |
| `stdlib/io.zx` | `fd_puts`, `print_str` | كتابة على fd باستخدام `write` |
| `stdlib/array.zx` | `arr_sum`, `arr_max`, `arr_min`, `arr_contains`, `arr_fill`, `arr_reverse`, `arr_copy` | مصفوفات عبر `&a` |
| `stdlib/bits.zx` | `bit_get`, `bit_set`, `bit_clear`, `bit_toggle`, `is_power_of_two`, `popcount8` | بتّات |
| `stdlib/ctype.zx` | `is_digit`, `is_alpha`, `is_upper`, `is_lower`, `is_space`, `to_upper`, `to_lower` | حروف ASCII |
| `stdlib/format.zx` | `int_to_str`, `int_to_hex`, `str_to_int`, `hex_nibble` | عدد ↔ نص |
| `stdlib/rand.zx` | `rand_next`, `rand_range` | أرقام عشوائية |
| `stdlib/sort.zx` | `arr_swap`, `arr_sort`, `arr_binary_search` | ترتيب وبحث |
| `stdlib/std.zx` | مستورد جامع | كل اللي فوق في سطر واحد |

الملفات كلها مكتوبة بـ Zvux فقط — تقدر تفتحها وتعدّلها وتضيف دوالك.

### 24.4 مثال كامل

```zvux
import "stdlib/std.zx"

print(gcd_i64(48, 18))
print(pow_i64(2, 10))
print(cstrlen("hello"))
print(str_cmp("abc", "abd"))
print_str("done\n");
exit(0)
```

النتيجة:

```text
6
1024
5
-1
done
```

### 24.5 الاختبار الجديد

`tests/m9_stdlib.zx` بيمتحن كل الدوال دي، واتضاف `expect_ok_bundled` في
`tests/run.sh` عشان يجمّع الملف أولاً وبعدين يترجمه ويشغّله.
النتيجة الكاملة بقت `passed=76 failed=0`.

### 24.6 حدود صادقة (مهم)

- `import` مش مدمج في `zvux0` ولا في المترجم الذاتي لسه — هو خطوة build
  في `zxbundle.sh`. يعني لازم تجمّع الملف قبل الترجمة.
- معاملات الدوال بتتخزن كـ `i64`، فدوال المصفوفات/الشرائح كمعاملات لسه
  مش مدعومة. دوال النصوص بتاخد عنوان النص (int) وتقرأه بـ `get8`.
- `stdlib/array.zx` بياخد `&a` وطول صريح؛ فحص الحدود هنا على مسؤوليتك لأنه بيكتب
  بـ `get64/put64` مباشرة.
- `stdlib/io.zx` خاص بـ Linux؛ لو جمّعت ملف بيستخدمه وهو هدف PE هتطلع
  رسالة `syscall stdlib is Linux-only`.

### 24.7 اللي بعده

هنتابع في مرحلة الإنشاء: إضافات لغوية (زي bitwise ops وbreak/continue)،
ثم توسيع المكتبة، وبعدين مرحلة التطوير التواصلي اللي انت عايزها.


---

## 25) M9.2: الـ Bitwise operators بالتفصيل ✅

### 25.1 إيه اللي اتضاف

ست معاملات جديدة خلّوا Zvux أقرب للغات النظام الحقيقية:

| المعامل | الاسم | مثال | النتيجة |
|---|---|---|---|
| `&` | AND | `12 & 10` | `8` |
| `|` | OR | `12 | 10` | `14` |
| `^` | XOR | `12 ^ 10` | `6` |
| `~` | NOT | `~0` | `-1` |
| `<<` | شيفت لليسار | `1 << 4` | `16` |
| `>>` | شيفت حسابي لليمين | `16 >> 2` | `4` |

اتعملوا في `bootstrap/stage0.asm` **و** `bootstrap/compiler.zx`، يعني
المترجم الذاتي نفسه فاهمهم، والـ fixed point (`zvux2 == zvux3`) لسه شغال.

### 25.2 الأولويات ببساطة

من الأعلى للأقل: `<< >>` → `+ -` → المقارنات → `&` → `^` → `|`.
فـ `1 | 2 & 4` معناها `1 | (2 & 4)` وطلعت `1`.

### 25.3 القوسين مع `~`

المعامل الأحادي في الـ Pratt parser محتاج قوسين لو بعده حاجة:

```zvux
print((~5) & 3);   // 2 — صح
print(~5 & 3);      // خطأ "unexpected token"
```

دى مش مشكلة ناقصة؛ دى طريقة الـ parser الحالية، وهتتحسن في مرحلة التطوير.

### 25.4 الاختبار

`tests/m9_bitwise.zx` مكتوب بالصيغة الصارمة (`;`) عشان يتترجم بالاتنين:

```bash
./build/zvux0 tests/m9_bitwise.zx -o a && ./a
./build/zvux2 tests/m9_bitwise.zx -o b && ./b
# الاتنين: 8 / 14 / 6 / -1 / 16 / 15 / -4 / 1 / 2
```

وضيفنا اختبار تالت في `run.sh` بيترجم نفس الملف بـ `zvux2` ويقارن النتيجة.
الإجمالي بقى `passed=76 failed=0`.

### 25.5 حدود صادقة

- كان فيه باگ قديم في `emit_print_int` بيطبع `-` وبعدين NUL بدل العدد
  السالب؛ اتصلّح دلوقتي، واختبارنا بيقارن `-1` و`-4` بالفعل.
- الشيفتات حالياً على 32-bit.

### 25.6 اللي بعده

دلوقتي إحنا في وضع الإنشاء وخلصنا M9.1 وM9.2. الخطوة اللي بعدها:
توسيع المكتبة (Result helpers / إدخال/إخراج) وبعدين نبدأ مرحلة التطوير
اللي انت عايزها.


---

## 26) سياسة "لغتي هي لغتي" ✅

انت قلت إنك مش عايز أي لغة تانية تدخل في لغتك، وده اتنفّذ حرفياً:

| الملف | اللغة | إيه دوره؟ |
|---|---|---|
| `bootstrap/stage0.asm` | assembly نقي | المترجم التمهيدي |
| `bootstrap/compiler.zx` | **Zvux فقط** | المترجم اللي بيترجم نفسه |
| `stdlib/*.zx` | **Zvux فقط** | المكتبة القياسية |
| `tests/*.zx` | **Zvux فقط** | الاختبارات والأمثلة |
| `tests/check_pe.sh` | Bash | فاحص هيكل PE للاختبار بس |
| `tests/bench.sh` | Bash | مقاييس الأداء بس |
| `tools/zxbundle.sh` | Bash | أداة بناء للاستيراد بس |
| `Makefile` | Make | أوامر البناء بس |

**كل كود اللغة نفسه مكتوب بلغته:** assembly للتمهيدي، وZvux للمترجم
الذاتي والمكتبة والاختبارات. أدوات البناء والاختبار بس هي اللي بالـ
Bash/Make، ودي مش جزء من لغتك. فاحص الـ PE اتنفذ بـ Bash/`xxd`:

```bash
bash tests/check_pe.sh build/m5_pe.exe
# PE32+ structure OK: build/m5_pe.exe bytes: 2560
```

الـ Bash والـ Make دول أدوات بس ورا الكواليس، مش جزء من لغة Zvux،
ومش موجودين في أي برنامج بيطلّعه المترجم. البرنامج الناتج x86-64 خالص،
بsyscalls مباشرة، من غير libc ولا linker ولا runtime.


---

## 27) M9.4: مكتبتا bits وctype ✅

### 27.1 bits.zx

```zvux
import "stdlib/bits.zx"
print(bit_get(8, 3))
print(bit_set(1, 3))
print(bit_clear(15, 2))
print(bit_toggle(15, 2))
print(is_power_of_two(16))
print(popcount8(173))
```

النتيجة `1 / 9 / 11 / 11 / 1 / 5`. دول بيستخدموا `& | ^ ~ << >>`
اللي ضفناهم في M9.2، يعني المكتبة والنمو مع بعض.

### 27.2 ctype.zx

```zvux
import "stdlib/ctype.zx"
print(is_digit(55))
print(is_alpha(65))
print(to_upper(97))
print(to_lower(65))
```

النتيجة `1 / 1 / 65 / 97`.

### 27.3 الاختبار

`tests/m9_stdlib_bits.zx` اتضاف للمشغّل، والإجمالي بقى
`passed=76 failed=0`. كل الدوال Zvux نقي وبدون أي تبعية.


---

## 28) M9.5: التنسيق والأرقام العشوائية ✅

### 28.1 format.zx

```zvux
import "stdlib/format.zx"
import "stdlib/str.zx"

let buf = [0, 0, 0, 0, 0, 0, 0, 0]
print(int_to_str(&buf, 0 - 123))
print(str_eq(&buf, "-123"))
print(str_to_int("12345"))
print(int_to_hex(&buf, 255))
print(str_eq(&buf, "ff"))
```

النتيجة `4 / 1 / 12345 / 2 / 1`. الدوال بتكتب بايتات في المخزن اللي
انت بتديه إياه، مفيش malloc ولا libc. `str_to_int` بيوقف أول ما يلاقي
حرف مش رقم، فـ `"12x"` يطلع `12`.

### 28.2 rand.zx

```zvux
import "stdlib/rand.zx"
let seed = [12345]
print(rand_next(&seed))
print(rand_range(&seed, 1, 6))
```

الحالة (state) جوه الـ array اللي بعتها، يعني تقدر تعمل أكتر من مولّد
في نفس البرنامج من غير ما يتداخلوا. الخوارزمية xorshift32 ثابتة =
نفس البذرة تعطي نفس النتيجة دايماً، وده مفيد للاختبارات.

### 28.3 الاختبار

`tests/m9_stdlib_format_rand.zx` اتضاف، والإجمالي بقى
`passed=76 failed=0`. كل hydrochlor
dاخل المكتبة Zvux نقي.


---

## 29) M9.6: البحث والترتيب ✅

### 29.1 str_find

```zvux
import "stdlib/str.zx"
print(str_find("hello world", "world"))
print(str_find("abc", "z"))
```

النتيجة `6` ثم `-1`. لو النص المطلوب فاضي بيرجّع `0`.

### 29.2 sort.zx

```zvux
import "stdlib/sort.zx"
let a = [5, 2, 9, 1]
print(arr_sort(&a, len(a)))
print(arr_binary_search(&a, len(a), 5))
```

النتيجة `4` ثم `2`. الترتيب selection sort في المكان، والبحث ثنائي
ومشروط إن المصفوفة تكون مرتّبة.

### 29.3 الاختبار

`tests/m9_stdlib_search_sort.zx` اتضاف، والإجمالي `passed=76 failed=0`.

### 29.4 الحالة النهائية لمرحلة الإنشاء

المكتبة دلوقتي غطّت: حسابات، نصوص، إدخال/إخراج، مصفوفات، بتّات،
حروف، تنسيق، عشوائي، بحث وترتيب. كلها `.zx` نقي. المترجم التمهيدي
Assembly نقي، والمترجم الذاتي Zvux نقي، والاختبارات `.zx`، والأدوات
Bash/Make بس ورا الكواليس.

---

## 30) Milestone 10: تحسينات عملية وتسهيل الاستخدام ✅

### 30.1 إصلاح فخّ الـ unary

كانت `!5 + 1` و`~5 & 3` بيفشلوا لحد ما تحط قوسين. السبب إن المترجم
التمهيدي كان بيكتب فوق سجل الأولوية `r12` وهو بيحلل `!` أو `~`، فالخارج
كان بيفقد ترتيب المعاملات. الظبط: حفظنا `r12` على الـ stack ورجّعناه بعد
التحليل. دلوقتي:`print(!5 + 1)` → `1`، و`print(~5 + 1)` → `-5`،
و`print(~5 & 3)` → `2`. المترجم الذاتي كان سليم في النقطه دي أصلاً.

### 30.2 إصلاح `print(0)` في المترجم الذاتي

في `emit_print_int` كان فيه امر `mov ecx, [rbp-16]` (32 بت) لكتابة
الرقم صفر، فالعنوان كان بيتقصّ وبيحصل segfault. كمان كان المؤشر بيتزود
بدل ما يتنقّص، فـ `'0'` ما كانش بيظهر. اصلحنا الاتنين. دلوقتي `print(0)`
شغال في `zvux0` و`zvux2` و`zvux3`.

### 30.3 أسماء متغيرات بكل اللغات (UTF-8)

الـ lexer في المترجمين بيقبل بايتات UTF-8 (القيمة >= 128) جوّه المعرّفات.
يعني تقدر تكتب:

```zvux
let متغير = 40;
let نتيجة = متغير + 1;
print(نتيجة);
print(0);
exit(0);
```

النتيجة `41` وبعدين `0`. الدوال والمتغيرات والأنواع كلها ليها نفس
الاسم بالبايتات بتاعته، مفيش ترجمة ولا table خارجية. النصوص العربية
كانت شغالة من الأول لأن السلاسل بتتخزن بايتات UTF-8 زي ما هي.

### 30.4 مسار المكتبات السهل

`import "math.zx"` دلوقتي بيدوّر في: مجلد الملف، جذر المشروع، وبعدين
`stdlib/`. يعني`tقدر تستورد المكتبة القياسية باسمها المختصر من غير
`stdlib/`. لسه كمان `import "stdlib/math.zx"` شغال زي ما كان.

ولو عايز أمر واحد يعمل حزمة + ترجمة + تشغيل:

```bash
bash tools/zvux demo.zx --run         # يشغّل البرنامج
bash tools/zvux demo.zx -o demo.bin   # يطلع ELF بس
bash tools/zvux demo.zx -t pe -o demo.exe  # PE32+ (التشغيل على Windows خطوتك)
```

مثال `demo.zx` داخل أي مجلد:

```zvux
import "math.zx"
print(gcd_i64(12, 18))
print(max_i64(7, 9))
exit(0)
```

النتيجة `6` وبعدين `9`.

### 30.5 الاختبارات

اتضافت ٥ اختبارات: `m10_unary` و`m10_unicode` و`m10_no_semi` (بـ `zvux0`)،
ونسخ للمترجم الذاتي `m10_unary_self` و`m10_unicode_self` و`m10_no_semi`.
الإجمالي بقى `passed=76 failed=0`.

```bash
make clean && make && make test
# passed=76 failed=0
```

### 30.6 الفاصلة المنقوطة بقت اختيارية في المترجم الذاتي

الـ lexer في `compiler.zx` بيحط `;` تلقائياً لما يلاقي سطر جديد بعد
قيمة أو بعد `)` أو `]` أو `}`. يعني الكود من غير فواصل منقوطة بيشتغل
في `zvux0` و`zvux2` بنفس الشكل:

```zvux
let a = 7
let b = 3
print(a + b)
if (a > b) {
    print(1)
} else {
    print(0)
}
exit(0)
```

النتيجة `10` وبعدين `1`. الفاصلة المنقوطة الصريحة لسه مقبولة زي ما هي،
وزيادة `;` بتعتبر جملة فاضية. لو كتبت `else` في سطر جديد بعد `}`،
المترجم هيحط `;` قبله — يفضّل تكتب `} else {` في نفس السطر.

---

## 31) Milestone 11: أول هدف AArch64 (أجهزة ARM) ✅

### 31.1 إيه اللي اتعمل

الملف `bootstrap/arm64.zx` مكتوب **Zvux نقي** — مفيش assembly خارجي ولا
Python ولا assembler. `zvux0` بترجمه لـ `build/zvux-arm64` (أداة شغالة على
x86-64)، والأداة دي بطلّع ملفات **ELF64 لـ AArch64** فيها تعليمات ARMv8-A
مشفّرة بالإيد:

- `MOVZ / MOVK` للقيم، `ADD / SUB / MUL / UDIV / MSUB` للحساب.
- `LDR / STR / STRB` للتخزين على الـ stack.
- `CBZ / CBNZ / B.cond / B` للـ `if` والـ `while`.
- `SVC #0` لنداءات Linux (`write = 64`, `exit = 93`).

البرنامج الناتج مفيهوش dynamic section ولا linker ولا libc — زي بالظبط
ملفات x86-64.

### 31.2 إيه اللي بيشتغل في هدف ARM الآن

```zvux
let a = 7
let b = 35
print(a + b)
if (a > b) {
    print(1)
} else {
    print(2)
}
let i = 0
while (i < 3) {
    print(i)
    i = i + 1
}
exit(0)
```

النتيجة `42 / 2 / 0 / 1 / 2`. كمان شغالة: النصوص كأرقام بس، الأولى
السالبة، الأسماء العربية، `%` و`/`، والأقواس والجمع بين المعاملات.

### 31.3 الأوامر

```bash
make                       # يبني zvux0 و zvux-arm64
make test-a64              # يترجم ويشغّل اختبار ARM
qemu-aarch64-static build/m11_arm64.a64
readelf -h build/m11_arm64.a64 | grep Machine   # AArch64
readelf -d build/m11_arm64.a64                  # no dynamic section
```

على جهاز ARM حقيقي (موبايل/ Raspberry Pi مع Linux) تشغّل الملف مباشرة
من غير qemu. الاختبار `tests/m11_arm64.zx` بيتخطّى لو `qemu-aarch64-static`
مش متثبّت عندك، فـ `make test` مش هيفشل بسببه.

### 31.4 بصراحة: إيه لسه مش شغال في ARM

الهدف الجديد لسه **Core subset**: مفيش نصوص/strings، مصفوفات، مؤشرات،
 structs، دوال، syscalls خام، ولا PE. هدف x86-64 لسه هو الكامل. الخطوة
الجاية هي توسيع الـ IR المشترك عشان كل الميزات تنقل لـ ARM وWASM من غير
ما نعيد كتابة المترجم كل مرة.

### 31.5 الاختبارات

`passed=76 failed=0` — اتضاف اختبار واحد `m11_arm64` بيشغّل فعلياً على
qemu-aarch64 ويتأكد إن مفيش dynamic section.


---

## 32) Milestone 12: قسم البيانات في هدف ARM (نصوص + مصفوفات) ✅

### 32.1 إيه اللي اتضاف بالظبط

بعد ما M11 سلّم هدف ARM بالحسابات والـ if والـ while، هنا ضفنا **قسم بيانات**
حقيقي جوه ملف ELF الناتج:

- الملف بقى فيه **PT_LOAD اتنين**: أول واحد للكود (قراءة/تنفيذ) على
  `0x400000`، والتاني للنصوص (قراءة/كتابة) على `0x410000`.
- ثابت النص (`"مرحبا"`) بيتبعت في الـ data section وقت الترجمة، والكود
  بيوصل له بتعليمة `ADR` (عنوان نسبي من الـ PC) — مفيش malloc ولا libc.
- الهروبات `\n` و`\t` و`\0` شغالة، والحروف العربية ب تنسخ كما هي UTF-8.

### 32.2 المصفوفات

```zvux
let a = [10, 20, 30]
print(a[0])        // 10
let i = 2
a[i] = a[0] * 4    // a[2] بقى 40
print(len(a))      // 3
```

المصفوفة بتتخزن في منطقة مخصصة على الـ stack، والفهرس بيتضرب في 8
(حجم العنصر) قبل الوصول. لسه **مفيش فحص حدود** — لو كتبت `a[9]` هتقرأ
منطقة تانية؛ ده موثّث كحدود حالية للنسخة دي.

### 32.3 أوامر التجربة

```bash
make                       # يبني zvux0 وzvux-arm64
make test                  # 60 اختبار
make test-a64              # اختبارات ARM بس
qemu-aarch64-static build/m12_arm64_data.a64
readelf -l build/m12_arm64_data.a64 | grep LOAD    # اتنين PT_LOAD
readelf -d build/m12_arm64_data.a64                # no dynamic section
```

### 32.4 النتيجة

`passed=76 failed=0`. اختبار `tests/m12_arm64_data.zx` بيطبع:

```
sum=60
len=3
40
sci: مرحبا
```

يعني النص والمصفوفة والفهرسة والكتابة فيها و`len` كلهم شغالين فعلياً على
qemu-aarch64. الـ self-hosting والـ fixed point والـ PE والـ x86 tests كلها
لسه زي ما هي — مفيش حاجة اتكسرت.

### 32.5 إيه لسه باقي لهدف ARM

دوال (functions)، مؤشرات، structs، syscalls خام، وPE. وكمان هدف WASM
للويب وMach-O لـ macOS. كل دول في الخريطة اللي بعد كده.


---

## 33) Milestone 13: هدف WebAssembly (الويب من غير إضافات) ✅

### 33.1 الفكرة

الملف `bootstrap/wasm.zx` مكتوب **Zvux نقي**، وبيطلّع ملف `.wasm` (was32 MVP)
بيشتغل في المتصفح أو أي WebAssembly runtime. الملف الناتج:

- مستورد منه `fd_write` و`proc_exit` من `wasi_snapshot_preview1` عشان
  الطباعة والخروج.
- بيصدّر memory واحدة و`_start`.
- **مفيش libc، مفيش runtime، مفيش JavaScript جوّه الملف** — زي باقي أهدافنا.

### 33.2 إيه اللي شغال

نفس نواة M11: `let` والأسناد و`print(عدد)` و`exit` و`if/else` و`while`
والحسابات والمقارنات والأقواس والstrings والأسماء العربية (كـ identifiers).
الاختبار `tests/m13_wasm.zx` اتشغّل فعلاً على WebAssembly host محلي وطلّع:

```
-42
2
0 1 2
21 5
42 245 5 0 -28 1 0 1 1 8
```

### 33.3 الأوامر

```bash
make                       # يبني zvux0 وzvux-arm64 وzvux-wasm
make test-wasm             # فحص هيكلي للملف الناتج
bash tests/check_wasm.sh build/m13_wasm.wasm
```

الفحص الهيكلي مكتوب **Bash نقي** (`tests/check_wasm.sh`) — بيقرأ الـ magic
والـ sections والواردات والمصدّرات من غير أي مترجم أو Python. للتجربة
العملية على أي WebAssembly host (متصفح أو Node أو wasmtime) حمّل الملف
ونادِ `_start` مع توفير `fd_write`.

### 33.4 لسه مطبّقش في WASM

النصوص كـ string literals والمصفوفات والدوال — دول في ARM وx86 بس لحد دلوقتي.
الخريطة الباقية: دوال على ARM، Mach-O لـ macOS، وPE32+ لـ ARM/Windows.

### 33.5 النتيجة

`passed=76 failed=0` — اختبار WASM اتضاف للـ acceptance runner، والـ
self-host fixed point والـ PE والـ x86 والـ ARM كلهم لسه أخضر.


---

## 34) Milestone 14: قسم البيانات في WebAssembly (نصوص + مصفوفات) ✅

### 34.1 النصوص

النصوص كلها بتتحط في **data section** حقيقية جوه ملف `.wasm` (القسم رقم 11)
ابتداءً من العنوان 512 في الـ linear memory. يعني `print("مرحبا\n")` بيترجم
لـ iovec يشاور على العنوان ده وبعدين `fd_write` — من غير أي JavaScript أو
مكتبة وسطية. الهروبات `\n` و`\t` و`\0` والحروف العربية شغالة زي ما هي.

### 34.2 المصفوفات

```zvux
let a = [10, 20, 30]
print("sum=")
print(a[0] + a[1] + a[2])   // 60
let i = 2
a[i] = a[0] * 4            // a[2] = 40
print(len(a))              // 3
```

العناصر بتتخزن كـ i64 (8 بايت لكل عنصر) في نفس الـ data section، والفهرس
بيتحول لعنوان وقت التشغيل بـ `i64.mul` و`i64.add` ثم `i64.load`/`i64.store`.
زي هدف ARM: **مفيش فحص حدود** لسه.

### 34.3 التجربة

```bash
make test-wasm
bash tests/check_wasm.sh build/m14_wasm_data.wasm
```

المتوقع من التشغيل على أي WASI host:

```
sci: مرحبا
sum=60
len=3
40
```

الاختبار الهيكلي بيفحص ترتيب الأقسام دلوقتي: `1 2 3 5 7 10 11`.

### 34.4 النتيجة

`passed=76 failed=0` — WASM بقى قريب جداً من ARM من ناحية القدرات، ولسه
دوال WASM وARM في الخريطة الباقية.


---

## 35) Milestone 15: دوال في WebAssembly ✅

### 35.1 الشكل

```zvux
fn add(a: i64, b: i64) -> i64 {
    return a + b
}
fn fact(n: i64) -> i64 {
    if (n < 2) { return 1 }
    return n * fact(n - 1)
}
print(add(7, 35))     // 42
print(fact(5))        // 120
```

الصيغة زي ما انت موّاد عليها في هدف x86 بالظبط: `fn الاسم(المعامل: i64) -> i64`.
الـ compiler بيعمل لكل دالة **type entry** و**function index** و**locals**
خاصة بيها. الدوال المصرّح عنها قبل استخدامها (والدالة تقدر تنادي نفسها).

### 35.2 اللي اتاختبر فعلاً

- معاملات و locals جوه الدالة.
- `return` جوّه `if` و`while`.
- استدعاء دالة من داخل دالة تانية، واستدعاء متداخل `add(fact(3), loopsum(4))`.
- **العودة الذاتية (recursion)** شغالة: `fact(5)` طلعت `120`.

### 35.3 أوامر

```bash
make test-wasm
bash tests/check_wasm.sh build/m15_wasm_fn.wasm
```

### 35.4 النتيجة

`passed=76 failed=0`. WASM بقى فيه دوال زي x86 — اللي فاضل بقى دوال على ARM
وMach-O وتأكيد تشغيل PE على Windows.


---

## 36) Milestone 16: دوال في AArch64 ✅

### 36.1 إيه اللي اتعمل

نفس صيغة الدوال في x86 وWASM بقت شغالة على ARM:

```zvux
fn fact(n: i64) -> i64 {
    if (n < 2) { return 1 }
    return n * fact(n - 1)
}
print(fact(5))   // 120
```

- الاستدعاء بيتعمل بـ `bl` مع label بيتحل في نهاية الترجمة.
- كل دالة ليها **إطار 4096 بايت** على الـ stack، وبتحفظ `x30` (عنوان الرجوع)
  في مكان خاص بيها — عشان كده العودية الذاتية (recursion) شغالة من غير ما
  تخبط في عنوان رجوع الدالة اللي استدعتها.
- نقطة الدخول (entry) بتعمل `branch` على جسم البرنامج الرئيسي عشان تتجاوز
  أجسام الدوال، وكل الـ labels بقت عناوين مطلقة في نفس الـ code buffer.

### 36.2 اختبار

```bash
make test-a64
qemu-aarch64-static build/m16_arm64_fn.a64
readelf -d build/m16_arm64_fn.a64     # no dynamic section
```

المتوقع: `42`, `120`, `10`.

### 36.3 النتيجة والباقي

`passed=76 failed=0` — دلوقتي اللغة عندها دوال على كل الأهداف الثلاثة
القابلة للتنفيذ (x86، ARM، WASM). اللي فاضل: Mach-O لـ macOS، وتأكيد تشغيل
PE على Windows، وبعض التحسينات زي فحص حدود المصفوفات و64-bit shifts.


---

## 37) Milestone 17: فحص حدود المصفوفات على ARM وWASM ✅

### 37.1 إيه اللي اتظبط

قبل كده كان فحص الحدود موجود على x86 بس (من M7.3). دلوقتي بقى موجود على
**AArch64** و**WebAssembly** كمان:

```zvux
let a = [10, 20, 30]
print(a[1])     // 20
a[2] = 99
print(a[2])     // 99
print(a[3])     // خطأ: خارج الحدود
```

- على ARM: المقارنة بتحصل مع طول المصفوفة المخزّن وقت الترجمة، ولو
  الفهرس سالب أو أكبر من أو يساوي الطول، البرنامج يروح على trap بيعمل
  `exit(1)`.
- على WASM: بنستخدم `local.tee` عشان نحتفظ بالفهرس، وبعدين `i64.ge_u`
  و`unreachable` جوّه `if` —يعني الـ module بيتوقف فوراً بـ trap.

### 37.2 التجربة

```bash
make test-a64
make test-wasm
qemu-aarch64-static build/m17_bounds.a64     # 20 / 99
```

النتيجة: `passed=76 failed=0`. دلوقتي قواعد الأمان (bounds checks) متطابقة
على كل الأهداف اللي بتتنفّذ فعلياً.


---

## 38) Milestone 18: حلقة `for` على كل الأهداف + أمثلة جاهزة ✅

### 38.1 `for`

كانت حلقة `for` موجودة على x86 بس. دلوقتي شغالة على AArch64 وWebAssembly:

```zvux
let s = 0
for (let i = 0; i < 5; i = i + 1) {
    s = s + i
}
print(s)   // 10
```

المترجم بيقرأ تعبير الزيادة (`i = i + 1`) من الملف قبل جسم الحلقة، بس
بيطلّعه بعد الجسم في الكود الناتج — عشان كده الترتيب الصح للتنفيذ متحفظ.

### 38.2 أمثلة جاهزة للتجربة

```bash
make examples
```

الملفات في `examples/`:

| الملف | بيعلمك إيه |
| --- | --- |
| `01_hello.zx` | طباعة نص عربي |
| `02_calc.zx` | العمليات الحسابية |
| `03_control.zx` | `if` / `while` / `for` |
| `04_arrays.zx` | المصفوفات و`len()` وفحص الحدود |
| `05_functions.zx` | الدوال والعودية الذاتية |

كلهم اتجربوا على x86 وARM وWASM قبل ما أرفعهم.

النتيجة: `passed=76 failed=0`.


---

## 39) Milestone 19: Mach-O لـ Apple Silicon ✅ (فحص هيكلي)

### 39.1 إيه اللي اتعمل

خطوة macOS اتفتحت: المترجم الجديد `bootstrap/macho.zx` بيستخدم نفس
مولّد تعليمات ARM، بس بيكتب ملف **Mach-O 64** بدل ELF:

```bash
make test-macos
bash tests/check_macho.sh build/m19_macho.macho
```

الملف فيه `LC_SEGMENT_64 __TEXT` للكود و`LC_SEGMENT_64 __DATA` للنصوص,
و`LC_MAIN` بيحدد نقطة الدخول. استدعاءات النظام بقت بـ `x16` و`svc #0x80`
زي ما macOS تتوقع على ARM64 (مش `x8`/`svc 0` بتاع Linux).

### 39.2 بصراحة شديدة

مفيش جهاز macOS هنا عشان أجرب التشغيل الفعلي. اللي اتأكد منه هو **الهيكل**
بس عبر `tests/check_macho.sh`. على Mac بـ Apple Silicon غالباً هتحتاج
توقيع ad-hoc قبل التشغيل:

```bash
codesign --force --sign - build/m19_macho.macho
chmod +x build/m19_macho.macho
./build/m19_macho.macho
```

لو نجح عندك، قولي وأسجّلها كخطوة متأكد منها. لو ظهر خطأ، ابعت لي رسالة
macOS وأصلّحها.

### 39.3 النتيجة

`passed=76 failed=0`. تبقى الأهداف: Linux x86 وLinux ARM وWASM (مُجرّبة
فعلياً)، PE وMach-O (مُتحقق من هيكلهم فقط).


---

## 40) Milestone 20: bitwise و64-bit shifts على ARM وWASM ✅

```zvux
print(12 & 10)     // 8
print(12 | 10)     // 14
print(12 ^ 10)     // 6
print(1 << 5)      // 32
print(256 >> 4)    // 16
```

المعاملات دي كانت موجودة على x86 بس؛ دلوقتي اتضافت لـ AArch64 وWASM
وMach-O. على ARM استخدمنا `and/orr/eor/lslv/asrv`، وعلى WASM
`i64.and/or/xor/shl/shr_s` — يعني القيمة 64-بت كاملة، مش 32-بت.

**تنبيه صادق:** نسخة x86 الأصلية لسه بتعمل الـ shifts على 32-بت. اللي اتظبط
هو ARM/WASM/Mach-O. x86 لسه خطوة لوحدها.

النتيجة: `passed=76 failed=0`.


---

## 41) Milestone 21: حسابات وshifts بـ 64-بت على x86 ✅

```zvux
print(1 << 40)              // 1099511627776
print((1 << 40) + 5)        // 1099511627781
print(0 - (1 << 40))        // -1099511627776
```

المشكلة كانت إن Stage-0 بيولّد `shl eax,cl` و`add eax,ecx` — يعنى 32-بت.
دلوقتي ضفنا REX.W قدام التعليمات دي، وطوّرنا `print(int)` نفسه ليقسم على
64-بت. القسمة والباقي (`/` و`%`) اتركوا 32-بت عشان ما نكسرش سلوك المكتبة،
و`stdlib/rand.zx` بقى يمسح حالة الـ xorshift32 صراحةً بـ `& 4294967295`.

أثناء الفحص طلع خطأ قديم مخفي في `bootstrap/macho.zx`: كان فيه متغيرين
متجاورين في نفس الـ ctx (220 و224) والاتنين بيكتبوا 8 بايت، فبيتراكبوا.
الـ 32-بت كان بيخلي الأثر يختفي؛ الـ 64-بت كشفه. اتحل بنقل الإزاحة لـ 232.

النتيجة: `passed=76 failed=0`.


---

## 42) من M24 لـ M32: إيه اللي اتضاف بعد ما الكراسة اتكتبت؟

اللي فات في الكراسة كان وصف دقيق لوقته. هنا بنلحق بالحالة الحالية بالتفصيل،
عشان تفضل الكراسة صالحة للاستخدام من غير ما تقرأ ملفات تانية.

### 42.1) M24 — structs على كل الأهداف

```zvux
struct Pair { a: i64, b: i64 }
let p = Pair { a: 10, b: 20 }
print(p.a)      // 10
p.b = 33
print(p.b)      // 33
```

الحقول `i64` فقط. شغالة على x86 وAArch64 (تنفيذ فعلي) وWASM وMach-O (فحص هيكل).
أثناء التنظيم اتصلّح خلل قديم في أولوية `a - f() + b` في Stage-0، وخلل تاني
في struct literal لما قيمة حقل تقرأ حقل من struct تاني.

### 42.2) M25 — منظومة إصدار

`LICENSE` (MIT)، `VERSION`، `CHANGELOG_AR.md`، `tools/install.sh`، وملف
`.github/workflows/ci.yml`. الـ tag `v1.4.0` اترفع. الـ CI بيفحص الهيكل بس على
Windows/macOS، وما بيّدّعيش تشغيل فعلي.

### 42.3) M26 — أخطاء متطابقة وفوضى

المترجم الذاتي بقى بيقول `zvux: error at line L:C <msg>` زي Stage-0 بالضبط.
واتضاف `tests/fuzz.sh` → `make fuzz`: سكربت Bash بيولّد برامج بالـ seed ويقارن
المترجمين في أربع حاجات: مفيش crash/hang، نفس القبول/الرفض، نفس مكان ونص
الخطأ، ونفس مخرجات البرنامج. اتسجّل baseline أداء تحت qemu، وتقليل syscalls
في `print` اتأجّل عن قصد لأن قياس qemu مش موثوق.

### 42.4) M27 — نفس شكل الخطأ على الخمسة مترجمين

```zvux
let x =اسم_مش_موجود
```

أي مترجم من الخمسة (Stage-0، الذاتي، ARM64، WASM، Mach-O) هيقول:
`error at line 1:9 unknown variable`. الاختبار `tests/m27_diag.zx` بيطابق النص.

اتصلّحوا كمان ثلاث خلايا كامنة:

1. المتغيّر النصي في المترجم الذاتي كان بيفقد طوله بعد إعادة التعيين. الطول
   اتخزّن في `set_strlen` / `get_strlen`، وسياق المترجم كبر لـ`alloc(1024)`.
2. Stage-0 كان بيرفض `s = "LONG"`؛ اتنظّم في `parse_assign`.
3. `&&`/`||` في المترجم الذاتي كان بيولّد `0F 94` (`setz`) بدل `0F 95`
   (`setnz`)، فالنتيجة كانت معكوسة. اتصحّح، والاختبار
   `tests/m7_shortcircuit.zx` بيطلع نفس النتيجة من `zvux0` لـ `zvux3`.

### 42.5) M28 — المؤشرات على ARM وWASM وMach-O

```zvux
let x = 41
let p = &x
print(*p)       // 41
*p = 7
print(x)        // 7
let q = alloc_zero(8)
*q = 42
print(*q)       // 42
let n = null
if (n == null) { print(1); }
```

على ARM وMach-O المؤشر عنوان 64-بت والخلية المقصودة 64-بت كمان (`ldr x` /
`str x`). على WASM المتغيّرات العددية ليها mirror في linear memory عند
`16384 + slot*8`، وكل دالة ليها منطقة 512 بايت. معاه bump allocator صغير
مكتوب داخل الكود المولّد — يعني البرنامج الناتج ما احتاجش libc ولا JS glue.
`alloc(n)` و`alloc_zero(n)` شغالين، وكمان تمرير المؤشر لدالة وتعديل الخلية
من جوه الدالة شغال:

```zvux
fn bump(p: i64) -> i64 { *p = *p + 1; return *p; }
let y = 5
print(bump(&y))  // 6
print(y)         // 6
```

### 42.6) M29 — الفوضى بقت أوسع

`tests/fuzz.sh` بقى بيعمل 15 شكل تعبير و17 شكل جسم. من الأشكال الجديدة:
`&&` و`||` مع دوال ليها تأثير جانبي، `!(a == b)`، استدعاء دوال، وإعادة تعيين
النصوص. جرّبنا خمسة seeds (`20261130`, `4242`, `88888`, `777`, `5`) × 80 حالة:
كلها `passed=80 failed=0`.

### 42.7) M32 — unary minus أخيرًا على كل الخلفيات

```zvux
print(-42)        // -42
let x = -5
print(-x)         // 5
print(0 - -3)     // 3
print(-(2 + 3))   // -5
print(-2 * 3)     // -6
```

كان شغال على ARM وWASM بس. ضفناه في `parse_primary` في Stage-0 وفي المترجم
الذاتي بأولوية أعلى من الضرب، فبقى متسق مع باقي الأهداف. دخل كمان في قواعد
الفوضى عشان ما يرجعش ينكسر.

### 42.8) الحالة النهائية والأوامر (قبل M34)

```bash
make clean && make && make test              # كان passed=92 failed=0
make test-a64 && make test-wasm && make test-macos
make fuzz FUZZ_N=80 FUZZ_SEED=20261130
readelf -d build/zvux2 | grep 'no dynamic section'
```

نقطة الثبات `zvux2 == zvux3` سليمة. اللي فاضل مش عيوب في الكود: تحقق تشغيل
PE وMach-O على أجهزة حقيقية (مش هينفع من غير جهازك أنت)، وقياس أداء حقيقي
قبل أي تعديل على syscalls الـ print.

---

## 43) M33–M34: آخر اللي اتظبط بالتفصيل

### 43.1) M33 — arena وتوحيد نهاية سطر `print`

في الإصدار v1.7.0 اتضاف `alloc` و`alloc_zero` لخلفيتي ARM64 وMach-O. الفكرة إن
المترجم يحجز مساحة BSS صفرية في الملف الناتج، ويخبي مؤشر التخصيص في آخر 8 بايت
من قطاع البيانات. كل مرة بنطلب ذاكرة، الكود المولّد بيقرأ المؤشر، يزوده بالمقدار،
يقربه لأقرب 8 بايت، ويكتبه من جديد. `alloc_zero` كمان بيصفّر البايتات، فالخلية
الجاية قيمتها صفر مضمون من غير libc.

كمان `print("نص")` على ARM64 وMach-O كان ما بيضيفش `\n`، بينما x86 وWASM بيضيفوه.
اتضافت كتابة newline بعد النص، فبقى شكل الإخراج متطابق على كل الأهداف.
الاختبار `tests/m33_alloc.zx` بيتشغّل فعليًا على x86 وARM، ويتفحّص هيكليًا على
Mach-O وWASM.

### 43.2) M34 — متغيرات النصوص والفهرسة على كل الخلفيات

قبل M34، `let s = "ab"` و`s = "LONG"` و`s[1]` كانوا شغالين على x86 والمترجم
الذاتي بس. في ARM64 وWASM وMach-O كان النص بيتعامل كقيمة عددية مؤقتة، فالمترجم
ما كانش عارف يفرّق بين متغير نصي ومؤشر أو عدد.

الحل إن كل خلفية بقت تحفظ **طول النص لكل slot** في جدول صغير أثناء الترجمة:
- الصفر معناه إن المتغير عدد/مؤشر عادي، فتتولّد تعليمات التحميل المعتادة.
- لو الطول أكبر من الصفر، `print(s)` بيطلّع عنوان النص من قطاع البيانات ويكتب
  البايتات، وبعدين يكتب `\n` زي باقي الأهداف.
- `s[i]` بيحسب `address + i` ويقرأ بايت واحد، ثم يوسّعه لـ i64. مثال:
  `"abc"[1]` → `98` لأن البايت التاني هو حرف `b`.
- `len(s)` بقى شغال كمان على ARM64 وMach-O.

الاختبار `tests/m34_str_var.zx` بيطبع:

```text
ab
LONG
79
```

آخر سطر هو `s[1]` من `"LONG"`، يعني حرف `O` (الكود 79).

### 43.3) M34 — `&&` و`||` بـ short-circuit حقيقي

المشكلة كانت إن `&&` في الخلفيات دي كان الـ lexer بيقرأه كرمزين `&` منفصلين.
فـ `0 && f()` كان المترجم بيحسب `f()` قبل ما يوصل للنتيجة، وده غلط لأن الدالة
ليها تأثير جانبي (مثلاً بتطبع رقم).

اتعمل رمز جديد للرمز المركّب (`123` لـ `&&` و`124` لـ `||`) في الخلفيات التلاثة،
واتضافت قفزة وقت التشغيل:
- في ARM64 وMach-O: `cbz`/`cbnz` بيقفزوا على الجهة اليمنى، وبعدها `cset` يحوّل
  النتيجة لـ `0` أو `1`.
- في WASM: `if (result i64)` بيرجّع القيمة المختارة من غير ما ينفّذ الفرع التاني.

الاختبار `tests/m34_shortcircuit_fn.zx` فيه دالة `h()` بتطبع `99` وترجّع `1`.
المخرج:

```text
0
1
99
1
99
1
0
0
```

يعني `0 && h()` ما نادتش `h`، و`1 || h()` كمان ما نادتش، بس `1 && h()` و
`0 || h()` نادوها. النتيجة في كل الحالات `0` أو `1`.

### 43.4) M34 — إصلاح `for` في المترجم الذاتي

المترجم الذاتي `bootstrap/compiler.zx` كان بيولّد `for` من غير اختبار للشرط قبل
جسم الحلقة، فالبرنامج بيفضل يلف للأبد. ثلاث أخطاء اتصلحوا:
1. بعد تحليل الشرط كان مقبض التوكن بيتقدّم لتوكن بعد `{`، فـ `parse_block` كان بيفتقد
   بداية الجسم. اتظبط يرجع لـ `{`.
2. اتحطّ `test eax,eax; jz <end>` قبل الجسم عشان الشرط يتحقق فعليًا.
3. جملة الخطوة كانت بتقرأ `)` بدل `;`؛ اتعملت إعادة مؤقتة لـ `;` مكان `)` وقت
   تحليل الجملة، وبعدين تترجّع.

الاختبار `tests/m34_self_for.zx` بيجمع `0+1+2+3` وبيطبع `6`. والمهم إن
`zvux2 == zvux3` لسه سليمة، يعني نقطة الثبات ما اتكسرتش.

### 43.5) M34 — فاحص Mach-O أذكى

`tests/check_macho.sh` كان بيفترض إن أول تعليمّة `b` ليها إزاحة ثابتة. البرامج
اللي فيها دوال بقت أول قفزة ليها إزاحة تانية، فالفاحص كان بيرفضهم خطأ. دلوقتي
بيقرأ الكلمة ويأكد إن `(word & 0xFC000000) == 0x14000000` وإن الإزاحة للأمام،
فبيقبل الشكلين.

### 43.6) الاختبارات والتحقّق النهائي

اتضافت ثلاثة ملفات:
- `tests/m34_str_var.zx`
- `tests/m34_shortcircuit_fn.zx`
- `tests/m34_self_for.zx`

واتربطوا بـ `tests/run.sh` و`Makefile` لكل الأهداف: x86، self-host، AArch64 تحت
qemu، WASM (فحص هيكلي + تشغيل فعلي بمضيف خارج الريبو)، وMach-O (فحص هيكلي).
عدد الملفات بقى 79، وعدد الفحوصات بقى 102 في وقت M34 (العدد الحالي 83 و107 بعد M35 في القسم 44).

```bash
make clean && make && make test              # في وقت M34: passed=102 failed=0
make test-a64 && make test-wasm && make test-macos
qemu-x86_64-static ./build/zvux0 bootstrap/compiler.zx -o build/zvux1
qemu-x86_64-static ./build/zvux1 bootstrap/compiler.zx -o build/zvux2
qemu-x86_64-static ./build/zvux2 bootstrap/compiler.zx -o build/zvux3
cmp -s build/zvux2 build/zvux3 && echo fixed-point-ok
readelf -d build/zvux2 | grep -q 'There is no dynamic section' && echo static-ok
make fuzz FUZZ_N=80 FUZZ_SEED=20261130
make fuzz FUZZ_N=80 FUZZ_SEED=4242
make fuzz FUZZ_N=80 FUZZ_SEED=88888
make fuzz FUZZ_N=80 FUZZ_SEED=777
make fuzz FUZZ_N=80 FUZZ_SEED=5
```

اللي فاضل عن قصد: تشغيل PE وMach-O على أجهزة حقيقية محتاج جهازك أنت، وقياس أداء
حقيقي قبل لمس syscalls الـ print. وتوسيع مخرجات **المترجم الذاتي** بالمصفوفات
وال structs والمؤشرات و`alloc_zero` اتنفّذ في M35 في القسم الجاي.

---

## 44) M35: المترجم الذاتي بيولّد نفس ميزات Stage-0 (v1.9.0)

القسم ده ملخّص، والتفصيل الهندسي كله في `M35_SELFHOST_AR.md`.

### 44.1) إيه اتغيّر؟

- `parse_atom` و`parse_postfix` اتضافوا عشان يتعاملوا مع `[...]` و`a[i]` و`.field`
  و`&x` و`*p` و`null` وstruct literals وarray literals.
- `register_structs` بيسجّل تعريفات الـ structs في طاولة منفصلة قبل التحليل،
  و`find_field` بيترجم اسم الحقل لإزاحته `8*index`.
- جداول `type/aux/base` اتضافت لكل slot بجانب جدول أطوال النصوص القديم، والـ ctx
  كبر لـ2048 بايت والـ prologue لـ512 بايت (64 slot).
- `alloc_zero` اتنولّد inline بنفس bump allocator بتاع `alloc` مع `rep stosb`.
- فاحص الحدود بيتولّد مرة واحدة وبيقفز له كل فاحص عبر patch؛ الرسالة
  `index out of bounds\n` والخروج برمز 3.

### 44.2) ليه الثبات ما انكسرش؟

كل الكود الجديد مكتوب بـ `let` ودوال و`get32/put32` و`if/while` بس.
يعني المترجم الذاتي لسه يقدر يترجم نسخته بنفسه، و`zvux2 == zvux3` بايت-ببايت.
استخدام الميزات الجديدة **داخل** `compiler.zx` نفسه اتأجّل لمرحلة تانية منفصلة.

### 44.3) الوثائق والاختبارات

- `LEARN_ZVUX_AR.md`: كورس تعليم اللغة، 18 درسًا وأمثلة وتمارين وحلول.
- `M35_SELFHOST_AR.md`: تقرير M35 التقني بالجداول والتعليمات والنتائج.
- اختبارات self-host جديدة `m35_self_array` و`m35_self_struct` و`m35_self_ptr`
  و`m35_self_bounds`، و`m34_str_var` اتضافت لقائمة self-host.
- العدد بقى 83 ملف اختبار و`passed=107 failed=0` في `make test`.

### 44.4) التحقق

كل الخلفيات (x86، self-host، AArch64، WASM، Mach-O، PE) نجحت، والـ fuzz 400 حالة
كلها `failed=0`، والربط الثابت سليم، وتشغيل WASM بمضيف خارج الريبو مطابق لـ x86.
