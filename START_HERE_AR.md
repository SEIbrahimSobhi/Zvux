# ابدأ من هنا — دليل Zvux العملي بالعربي

> هذا الملف هو أقصر طريق لتفهم المشروع وتجربته على جهازك خطوة بخطوة.
> الشرح المطوّل لكل ميلستون موجود في `ZVUX_HANDBOOK_AR.md`.
> ولو عايز تتعلم اللغة نفسها من الصفر، ابدأ بـ `LEARN_ZVUX_AR.md`.
> ولو عايز التفاصيل التقنية لـ M36، اقرأ `M36_SELFHOST_AR.md`.
> ولو عايز التفاصيل التقنية لـ M35، اقرأ `M35_SELFHOST_AR.md`.

---

## 1) إيه هي Zvux باختصار؟

Zvux لغة برمجة صغيرة سريعة، هدفها إن البرنامج الناتج منها:
- **زيرو تبعيات**: مفيش libc، مفيش runtime، مفيش مكتبات ديناميكية، مفيش linker.
- **مترجم من الصفر**: المترجم التمهيدي `bootstrap/stage0.asm` مكتوب assembly نقي،
  والمترجم الذاتي `bootstrap/compiler.zx` مكتوب بـ Zvux نفسه (من غير Python).
- **متعدد الأهداف**:

| الهدف | الملف الناتج | الحالة |
|---|---|---|
| Linux x86-64 | ELF64 بـ syscalls مباشرة | كامل |
| Windows x86-64 | PE32+ يستورد KERNEL32.DLL | هيكلياً (التشغيل لسه محتاج تجربة منك على Windows) |
| Linux AArch64 | ELF64 بتعليمات ARMv8 مكتوبة بالإيد | كامل: دوال + نصوص + متغيرات نصوص + `&&`/`||` + مصفوفات + structs + مؤشرات |
| Web | wasm32 + WASI | كامل: دوال + نصوص + متغيرات نصوص + `&&`/`||` + مصفوفات + structs + مؤشرات + arena |
| macOS ARM64 | Mach-O 64 | هيكلياً (التشغيل لسه محتاج تجربة منك على Mac) + متغيرات نصوص + `&&`/`||` + structs + مؤشرات |

الاختبارات: `passed=117 failed=0` (الإصدار `v1.10.0`). وفحص الفوضى: `make fuzz`.
الدليل ده بيشمل structs ومؤشرات وunary minus ومتغيرات النصوص وshort-circuit على كل الأهداف،
وكمان المترجم الذاتي `zvux2` بقى يولّد كل ميزات `zvux0`: المصفوفات والstructs والمؤشرات
و`alloc_zero` وslices و`Result`/`match` و`const` وhex/binary.

---

## 2) حضّر جهازك (Kali Linux)

```bash
sudo apt update
sudo apt install -y git nasm binutils xxd build-essential qemu-user-static
```

- `nasm`: يحوّل الـ bootstrap assembly لـ `zvux0`.
- `binutils`: فيها `readelf` و`objdump` لفحص الملفات.
- `qemu-user-static`: يخلّيك تشغّل اختبارات ARM وx86 داخل بعضها.

على Windows: استخدم WSL بنفس الأوامر، أو Kali في VM. تشغيل ملفات `.exe` الناتجة
لسه متوقف على تجربتك أنت — إحنا فحصنا الهيكل بس ولم نقل "شغال على Windows".

---

## 3) نزّل المشروع وابنِه

```bash
git clone https://github.com/SEIbrahimSobhi/Zvux.git
cd Zvux
make clean
make
make test
```

المتوقع في الآخر:

```
----
passed=117 failed=0
```

لو شفت `passed=117 failed=0` يبقى كل حاجة تمام.

الأدوات اللي اتولدت في `build/`:

| الأداة | اللي بتعمله |
|---|---|
| `build/zvux0` | المترجم التمهيدي (من assembly) |
| `build/zvux1` | Zvux مترجم بـ zvux0 |
| `build/zvux2` | النسخة الذاتية النهائية |
| `build/zvux-arm64` | مترجم AArch64 |
| `build/zvux-wasm` | مترجم WebAssembly |

---

## 4) اكتب أول برنامج لك

أنشئ ملف `hello.zx`:

```zvux
let a = 7
let b = 35
print("sum = ")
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

> ملاحظة: الفاصلة المنقوطة اختيارية في آخر السطر. المترجم بيحطها تلقائياً
> بعد رقم أو متغير أو `)` أو `]` أو `}`.

### 4.1 شغّله على Linux x86-64

```bash
./build/zvux0 hello.zx -o hello
chmod +x hello
./hello
```

المتوقع:

```
sum = 42
2
0
1
2
```

### 4.2 بأمر واحد (الأسهل)

```bash
bash tools/zvux hello.zx --run
```

الأداة `tools/zvux` بتعمل bundle للـ imports ثم تترجم ثم تشغّل.

### 4.3 شغّله على ARM64 (من داخل جهازك x86)

```bash
./build/zvux-arm64 tests/m12_arm64_data.zx -o demo.a64
qemu-aarch64-static demo.a64
```

لو عندك جهاز ARM حقيقي (موبايل/RPi مع Linux) تنسخ الملف وتشغّله مباشرة:
```bash
chmod +x demo.a64 && ./demo.a64
```

### 4.4 شغّله على الويب (WASM)

```bash
make test-wasm
bash tests/check_wasm.sh build/m13_wasm.wasm
```

الملف `build/m13_wasm.wasm` بيشتغل في أي WebAssembly runtime مع WASI.
الاختبار الهيكلي جوه المشروع Bash نقي. للتشغيل الفعلي استخدم أي host يدعم
`wasi_snapshot_preview1.fd_write` (متصفح مع WASI، أو Node، أو wasmtime).

### 4.5 ملف Windows (هيكلياً)

```bash
make inspect-m5
bash tests/check_pe.sh build/m5_pe.exe
```

المتوقع: `PE32+ structure OK: build/m5_pe.exe bytes: 2560`.
**لا نعتبره "شغال على Windows" لحد ما انت تجربه وتقولي.**

---

## 5) قواعد اللغة الأساسية (كل اللي محتاجه تبدأ)

| الظاهر | المعنى | مثال |
|---|---|---|
| `let x = 5` | تعريف متغير | `let n = 10` |
| `x = x + 1` | تعديل متغير | `i = i + 1` |
| `print(x)` | طباعة عدد صحيح + سطر جديد | `print(-42)` |
| `print("نص")` | طباعة نص (على x86 وARM) | `print("مرحبا\n")` |
| `exit(0)` | خروج بكود معين | `exit(1)` |
| `if (...) { } else { }` | شرط | `if (a > b) { ... } else { ... }` |
| `while (...) { }` | حلقة | `while (i < 3) { ... }` |
| `+ - * / %` | حسابات | `b % a` |
| `== != < <= > >=` | مقارنات (ترجع 1 أو 0) | `a == 7` |
| `fn f(a: i64) -> i64 { return a }` | دالة (على x86 وARM وWASM) | `fn sq(x: i64) -> i64 { return x*x }` |
| `[1, 2, 3]` | مصفوفة (على ARM) | `let a = [10, 20, 30]` |
| `a[i]` / `a[i] = v` / `len(a)` | قراءة/كتابة/طول المصفوفة | `a[2] = 99` |
| `// ...` | تعليق | `// ده تعليق` |
| أسماء عربية | مقبولة كمتغيرات | `let متغير = 8` |

---

## 6) أوامر الفحص المهمة

```bash
make test                 # كل الاختبارات (61)
make test-a64             # اختبارات ARM بس
make test-wasm            # فحص هيكل WASM
make bench N=5            # قياس السرعة على جهازك
readelf -h build/zvux2 | grep Machine
readelf -d build/zvux2    # لازم يقول: There is no dynamic section
readelf -d build/m11_arm64.a64
bash tests/check_pe.sh build/m5_pe.exe
```

البرامج الناتجة **لا تحتوي على dynamic section** — دي أقوى دليل إنها
زيرو تبعيات.

---

## 7) Self-hosting (الترجمة الذاتية)

```bash
./build/zvux0 bootstrap/compiler.zx -o build/zvux1
./build/zvux1 bootstrap/compiler.zx -o build/zvux2
./build/zvux2 bootstrap/compiler.zx -o build/zvux3
cmp build/zvux2 build/zvux3 && echo "fixed point OK"
```

`zvux2` و`zvux3` لازم يكونوا متطابقين بالبايت — يعني المترجم بيترجم نفسه
لنفسه من غير تغيير.

---

## 8) لو حصل خطأ

| المشكلة | السبب المحتمل | الحل |
|---|---|---|
| `nasm: command not found` | nasm مش متثبت | `sudo apt install nasm` |
| `qemu-x86_64-static: not found` | qemu مش متثبت | `sudo apt install qemu-user-static` |
| اختبار ARM بيقول SKIP | `qemu-aarch64-static` غير موجود | ثبّت `qemu-user-static` |
| `cannot open input` | اسم الملف غلط أو المسار غلط | تأكد من `ls` ومن مكانك |
| `unexpected token` | قوس أو تعريف ناقص | راجع السطر اللي ظهر في رسالة الخطأ |
| أرقام البنchmark مختلفة عن اللي هنا | الجهاز مختلف، وqemu بيضيف overhead | شغّل `make bench N=5` على جهازك واستخدم أرقامك |

لو حصل أي خطأ تاني، ابعت لي الـ output كامل وأشرح لك معناه سطر بسطر.

---

## 9) تنبيه أمني مهم

التوكن اللي اتبعت لي استخدمته **فقط** جوّه رابط الـ push،
وماتخزنش في أي ملف أو `.git/config`. لو غيّرت الـ remote بنفسك،
**ما تحطش التوكن في الملف** — استخدمه في الأمر فقط:

```bash
git remote set-url origin https://github.com/SEIbrahimSobhi/Zvux.git
git push "https://<TOKEN>@github.com/SEIbrahimSobhi/Zvux.git" main:main
```

---

## 10) جرّب الأمثلة الجاهزة

```bash
make examples
```

هتلاقي في `examples/` خمس ملفات: تحية عربية، حسابات، شرط وحلقات، مصفوفات،
ودوال مع العودية الذاتية. كل واحد فيهم اتنفّذ فعلياً على x86 وARM وWASM قبل ما
أرفعه. افتح أي ملف وبدّل الأرقام أو النصوص وجرّبه.

---

## 11) إيه لسه تحت التطوير (بصراحة)

- Mach-O لـ macOS/iOS اتنفّز وفحصناه هيكلياً، بس التشغيل عليه محتاج جهاز Apple (شوف القسم 11 في الدليل).
- تشغيل PE على Windows لازم يتأكد منه صاحب الجهاز — ملف PE اتعمل وفحصناه
  structurally بس، ومادعيناش إنه شغّال على Windows لحد ما انت بتجربه.
- 64-bit shifts صريحة في تعبيرات x86 لسه محتاجة تحسين.

اللي اتنفّز بالفعل: دوال على كل الأهداف الثلاثة، `for` على كل الأهداف،
وفحص حدود المصفوفات على x86 وARM وWASM. الخريطة الكاملة في نهاية
`ZVUX_HANDBOOK_AR.md`.

---

**الخلاصة:** نزّل → `make clean && make && make test && make fuzz` → لو `passed=76 failed=0`
يبقى تقدر تبدأ تكتب `hello.zx` وتشغّله بالأوامر فوق. وأنا معاك في أي خطوة.
