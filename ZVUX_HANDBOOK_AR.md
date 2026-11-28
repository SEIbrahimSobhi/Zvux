# دليل Zvux العربي — النسخة التعليمية الموحّدة (M1–M5)

> هذا الملف هو "الكراسة" اللي طلبتها. هيزيد ويتحدّث بعد M6 (الـ self-hosting).
> كل الكلام هنا بالعربي وبتفصيل، ومكتوب عشان تفتحه وتطبّق منه خطوة بخطوة على جهازك.

---

## 0) قبل ما نبدأ: Zvux هو إيه بالظبط؟

**Zvux** لغة برمجة صغيرة وسريعة بتاعة مؤلفها (Hacker Z24). الملفات بتاعتها بتنتهي بـ `.zx`.
الهدف منها إنها تكون:

- **سريعة جداً**: الكود بيترجم لآلة x86-64 مباشرة، مش بايثون ولا JS ولا C.
- **خفيفة جداً**: مفيش libc، مفيش LLVM، مفيش GCC، مفيش linker، مفيش runtime خارجي.
- **سهلة**: الجمل قريبة من C بس أصغر وأوضح.
- **متميزة**: المترجم نفسه مكتوب بـ assembly نقي (`bootstrap/stage0.asm`) وبيطلّع ELF64 أو PE32+ بإيده.

المترجم اسمه **`zvux0`** (Stage-0). هو برنامج لينكس x86-64. بياخد ملف `.zx` وبيطلّع ملف executable.

الcommittee الحالية:

| المرحلة | اللي اتضاف | البوابة |
|---|---|---|
| M1 | حساب، أولويات، print، exit، تشخيص | 6 اختبارات |
| M2 | مقارنات، if/else، while/for، fn، recursion | 11 اختبار |
| M3 | نصوص، مصفوفات، شرائح، مؤشرات، structs | 15 اختبار |
| M4 | const، null، arena، Result، تشخيص ملوّن | 22 اختبار |
| M5 | syscall stdlib + هدف PE32+ | 26 اختبار |

المتبقي: **M6** (إن اللغة تترجم نفسها بنفسها بدل الـ assembly) وتحسينات زي `match` وhex literals.

---

## 1) تجهيز جهازك (Kali Linux x86-64 هو الأسهل)

افتح terminal واكتب بالترتيب:

```bash
sudo apt update
sudo apt install -y git nasm binutils xxd
uname -m
```

المفروض تطلع `x86_64`. لو طلعت `aarch64` (مثلاً Raspberry أو Mac بـ VM ARM)، هتحتاج كمان:

```bash
sudo apt install -y qemu-user-static
```

بس انتبه: **البرامج اللي بtolّدها Zvux لسه x86-64**. يعني حتى لو المترجم اشتغل على ARM بـ qemu، البرنامج الناتج محتاج آلة x86-64 أو qemu عشان يتشغّل. أحسن حاجة إن جهازك يكون x86-64 زي ما انت متوقع.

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
passed=26 failed=0
```

لو شفت `passed=26 failed=0` يبقى كل حاجة تمام.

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
python3 tests/check_pe.py prog.exe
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

> تنبيه صادق: `&&` و`||` لسه مش short-circuit؛ يعني الطرفين الاتنين بيتحسبوا.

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

الـ ABI بتاع الدوال内部ي: المعاملات في `rdi, rsi, rdx, rcx, r8, r9` والرجوع في `eax`. حد المعاملات 6.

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

الـ arena بيزيد بس، مفيش `free`، وحجمه 64 KiB. تجاوزه مش مفحوص وقت التشغيل.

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

- الأرقام **عشرية بس**. `577` بدل `0x241`.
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
python3 tests/check_pe.py demo.exe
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
2. مفيش hex literals → اكتب عشري.
3. حد المتغيرات 32، حد معاملات الدوال 6.
4. مفيش فحص حدود للمصفوفات/الشرائح.
5. مفيش `free`؛ الـ arena بيزيد بس.
6. `&&` و`||` مش short-circuit.
7. مفيش `match` ولا deep copy للـ Result.
8. الـ PE مش قابل للتشغيل على لينكس؛ والـ syscall stdlib مش متاح في PE.

---

## 10) خريطة الملفات في الريبو

| الملف | الوظيفة |
|---|---|
| `bootstrap/stage0.asm` | المترجم كامل + الـ ELF/PE emitters |
| `Makefile` | build/test/inspect/inspect-m2..m5 |
| `README.md` | الشرح المفصّل لكل مرحلة (القسم 16 لـ M5) |
| `ZVUX_HANDBOOK_AR.md` | **هذا الملف** — الدليل العربي الموحّد |
| `tests/*.zx` | أمثلة واختبارات M1–M5 |
| `tests/run.sh` | مشغّل الاختبارات |
| `tests/check_pe.py` | فاحص هيكل PE32+ (للاختبار بس) |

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
python3 tests/check_pe.py build/m5_pe.exe
```

---

## 12) إيه اللي هتعمله بالظبط على جهازك بعد ما تقرأ هنا؟

1. ثبّت `git nasm binutils xxd` (وزود `qemu-user-static` لو ARM).
2. `git clone https://github.com/SEIbrahimSobhi/Zvux.git && cd Zvux`.
3. `make clean && make && make test` → لازم `passed=26 failed=0`.
4. جرّب `./build/zvux0 tests/m1_arith.zx -o m1 && ./m1`.
5. جرّب `./build/zvux0 tests/m5_fileio.zx -o m5io && ./m5io`.
6. جرّب `./build/zvux0 tests/m5_pe.zx -o m5.exe -t pe` ثم `python3 tests/check_pe.py m5.exe`.
7. انقل `m5.exe` لجهاز Windows وشغّله؛ المتوقع `zvux-pe / 7 / 9`.
8. لو حصل أي fail، ابعتلي سطر الأمر ورسالة الخطأ كما هي.

بعد ما تؤكد M6 هزود هنا قسم الـ self-hosting وكل تحسينات اللغة، وهبقى عندك ملف واحد فيه كل حاجة من أول سطر كود لح لحظة التشغيل على جهازك.


---

## 13) حالة M6 (مستبعد رسمياً لحد ما توافق)

M5 اكتمل واتدفع في `1845a2d`، والدليل ده في `d073b7b`. الخطوة اللي بعده هي **M6: self-hosting** يعني إن Zvux يترجم نسخته بنفسه بدل ما نعتمد على `bootstrap/stage0.asm`.

**الوضع الحالي:** متوقف عند موافقتك الصريحة. القاعدة اللي اتفقنا عليها من أول المشروع إن كل milestone جديد محتاج "ابدأ في M6" منك، زي ما حصل في M1–M5. الرسالة الآلية اللي وصلتني قالت أكمّل الهدف، بس مش فيها موافقة على M6، فمش هبدأه من غير كلمة منك.

**اللي هيحصل بعد الموافقة:**

1. تصميم مصدر `.zx` يمثّل المترجم نفسه (أو جزء كبير منه) بدل الـ assembly.
2. بوابة اختبار جديدة: المترجم الجديد يترجم `tests/*.zx` وينتج نفس الـ ELF/PE.
3. تحديث هذا الملف بقسم M6 كامل، ورفع commit أخير.

لو عايز تبدأ، اكتبلي بالظبط: **"ابدأ في M6"**.
