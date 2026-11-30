# كورس Zvux بالعربي — من أول سطر كود لمشروع كامل (M35)

> ده ملف تعليمي مستقل. الهدف إنك تفتحه من أول سطر وتطلع آخره وأنت قادر تكتب
> برامج Zvux بنفسك على x86-64 وAArch64 وWASM، وتفهم إيه اللي بيحصل جوه المترجم.
> كل الشرح بالعربي المصري، وكل مثال له نتيجة متوقّعة وحلول للتمارين في الآخر.

---

## 0) قبل ما تبدأ: Zvux إيه وليه مختلف؟

**Zvux** لغة برمجة صغيرة للملفات اللي امتدادها `.zx`. الفكرة إنك تكتب كود
قريب من C بس أصغر، والمترجم يطلّع ملف تنفيذي **من غير أي تبعية**:

- مفيش libc، مفيش runtime خارجي، مفيش مكتبات ديناميكية، مفيش linker،
  مفيش LLVM/GCC/Clang/QBE.
- المترجم نفسه مكتوب جزئيًا بـ assembly نقي (`bootstrap/stage0.asm`)، وجزئيًا
  بلغة Zvux نفسها (`bootstrap/compiler.zx`)، وبيترجم نسخته بنفسه.
- البرنامج الناتج بيتكلّم مع النظام مباشرة بـ syscalls على Linux، أو WASI على
  الويب، أو KERNEL32.DLL على Windows، أو Mach-O على macOS.

### الأهداف اللي تقدر تشتغل عليها

| الهدف | الأمر | حالة التشغيل |
|---|---|---|
| Linux x86-64 | `./build/zvux0 file.zx -o prog` | كامل |
| Linux AArch64 | `./build/zvux-arm64 file.zx -o prog.a64` | كامل تحت qemu |
| WebAssembly | `./build/zvux-wasm file.zx -o prog.wasm` | كامل مع مضيف WASI |
| Windows PE32+ | `./build/zvux0 file.zx -o prog.exe -t pe` | هيكل بس محتاج جهازك |
| macOS Mach-O | `./build/zvux-macho file.zx -o prog.macho` | هيكل بس محتاج جهازك |

### تجهيز سريع

```bash
sudo apt update
sudo apt install -y git nasm binutils xxd qemu-user-static
git clone https://github.com/SEIbrahimSobhi/Zvux.git
cd Zvux
make clean && make && make test
```

لازم تشوف في الآخر:

```text
passed=... failed=0
```

> العدد بيتكبر مع كل ميلستون. المهم `failed=0`.

---

## 1) أول برنامج: `print` و`exit`

```zvux
// تعليق من هنا لآخر السطر
print("مرحبا بك في Zvux!\n")
exit(0)
```

- `//` بتعمل تعليق.
- `print(...)` بيكتب قيمة عدد أو نص. النص نفسه ما بيضيفش سطر جديد إلا لو
  كتبت `\n` جوه، أو لو طابعت متغير نصي فالمترجم بيضيف سطر جديد تلقائيًا.
- `exit(0)` معناها البرنامج خلص بنجاح. أي قيمة غير صفر معناها خطأ.

جرّبه:

```bash
./build/zvux0 examples/01_hello.zx -o hello
./hello
```

المتوقع:

```text
مرحبا بك في Zvux!
```

**قاعدة ذهبية:** لو حذف `exit(0)`، البرنامج هيكمل لآخر سطر ويرجع، بس يفضّل
إنك تكتبه عشان تتحكم في كود الخروج.

---

## 2) المتغيّرات والأنواع

```zvux
let a = 7;
let b = 35;
let name = "أحمد";
print("a = ");
print(a);
print(name);
```

- `let` بتعرّف متغير جديد.
- النوع الأساسي للأعداد هو `i64` (عدد صحيح 64-بت، موجب أو سالب).
- النصوص بتتخزّن كبايتات UTF-8، وبتتطبّع كما هي.
- الـ `;` اختياري في أغلب الأماكن؛ في الكورس هنكتبه عشان أوضح، بس examples
 قديمة بتكتب من غيره والمترجم بيقبل.
- المتغيّر العادي بياخد نوعه من القيمة اللي بعد `=`، يعني `let x = 10;`.
- التعليق الصريح بالنقاط `:` محجوز حاليًا لـ `Result` بس، زي
  `let r: Result[i64, i64] = Ok(5);` (الدرس 11). كتابة `let x: i64 = 10;`
  هتطلّع خطأ.

### إعادة التعيين

```zvux
let x = 1;
x = 9;
print(x);   // 9
```

### الثوابت

```zvux
const LIMIT = 100;
print(LIMIT);
```

`const` معناها ما ينفعش تعطيها قيمة تانية بعدين؛ المترجم هيقولك خطأ لو حاولت.

---

## 3) الحسابات والأولويات

```zvux
let a = 7;
let b = 5;
print(a + b);   // 12
print(a - b);   // 2
print(a * b);   // 35
print(a / b);   // 1  (قسمة صحيحة)
print(a % b);   // 2
print((a + b) * 2); // 24
print(-a);      // -7
```

### الأولوية من الأعلى للأقل

1. الأقواس `(` `)`
2. unary `-` و`!` (النفي)
3. `* / % << >>`
4. `+ - & ^`
5. `|`
6. المقارنات `== != < > <= >=`
7. `&&`
8. `||`

### Bitwise وShifts

```zvux
print(6 & 3);    // 2
print(6 | 3);    // 7
print(6 ^ 3);    // 5
print(1 << 4);   // 16
print(32 >> 2);  // 8
```

> على x86 والـ self-host الشifts بـ64-بت. القسمة والباقي 32-بت عن قصد عشان
> الثبات والبساطة.

### literals إضافية

```zvux
print(0x10);    // 16
print(0b1010);  // 10
```

---

## 4) المقارنات والمنطق (مهم: short-circuit)

```zvux
let a = 5;
let b = 7;
print(a < b);   // 1
print(a == b);  // 0
print(a != b);  // 1
print(!(a == b)); // 1
```

النتيجة دايمًا `1` (صح) أو `0` (غلط).

### `&&` و`||` مش زي بعضهم

```zvux
fn noisy() -> i64 {
    print("اتناديت\n");
    return 1;
}

print(0 && noisy());  // ما بيطبعش "اتناديت"
print(1 || noisy());  // ما بيطبعش "اتناديت"
print(1 && noisy());  // بيطبع "اتناديت" ويرجّع 1
print(0 || noisy());  // بيطبع "اتناديت" ويرجّع 1
```

ده اسمه **short-circuit**:

- في `A && B` لو `A` = 0، المترجم ما بيحسبش `B` خالص.
- في `A || B` لو `A` = 1، المترجم ما بيحسبش `B` خالص.
- النتيجة النهائية دايمًا `0` أو `1`، حتى لو الدالة رجّعت 99.

ده مهم جدًا لو الدالة ليها تأثير جانبي زي طباعة أو تعديل متغير.

**تمرين 1:** اكتب برنامج يطبع `skip` لو `x == 0 && slow()`، و`run` غير كده.
الحل في آخر الملف.

---

## 5) الشرط والحلقات

### `if / else`

```zvux
let n = 5;
if (n > 3) {
    print("كبير\n");
} else {
    print("صغير\n");
}
```

### `while`

```zvux
let i = 0;
while (i < 3) {
    print(i);
    i = i + 1;
}
```

المتوقع:

```text
0
1
2
```

### `for`

```zvux
let s = 0;
for (let i = 0; i < 4; i = i + 1) {
    s = s + i;
}
print(s);   // 6
```

الشكل:

```zvux
for (initializer; condition; step) {
    // جسم الحلقة
}
```

> في M34 اتصلّح `for` في المترجم الذاتي نفسه: الشرط بيتاختبر قبل الجسم،
> وجملة الخطوة بتتحلل صح قبل `)`. لو عندك نسخة قبل v1.8.0، الحلقة دي كانت
> ممكن تلف للأبد.

**تمرين 2:** اطبع جدول الضرب في 3 من 1 لـ5 بـ `for`.

---

## 6) الدوال والـ recursion

```zvux
fn add(a: i64, b: i64) -> i64 {
    return a + b;
}

fn fact(n: i64) -> i64 {
    if (n < 2) {
        return 1;
    }
    return n * fact(n - 1);
}

print(add(2, 3));  // 5
print(fact(5));    // 120
```

قواعد مهمة:

- عرّف الدالة قبل ما تستخدمها (الترتيب مهم في المترجمات الصغيرة).
- `return` بيوقف الدالة ويرجّع القيمة.
- الدالة تقدر تنادي نفسها (recursion).
- المعاملات ليها أسماء محلية، ومفيش تصادم مع المتغيرات العامة.
- الدوال بت storage محدود: سعة الدوال والمحليات اتوسّعت في M7.5، بس لسه
  فيه سقف عملي؛ لو عندك مئات الدوال قسّم الكود.

**تمرين 3:** اكتب `fib(n)` بالـ recursion واطبع أول 8 قيم.

---

## 7) النصوص: literals ومتغيرات وفهرسة

```zvux
let s = "abc";
print(s);       // abc + سطر جديد
print(len(s));  // 3
print(s[1]);    // 98  (كود البايت 'b')
```

### إعادة تعيين النص

```zvux
let s = "ab";
print(s);       // ab
s = "LONG";
print(s);       // LONG
print(s[1]);    // 79  (كود 'O')
```

### UTF-8

```zvux
let g = "مرحبا";
print(g);
print(len(g));
```

`len(g)` بيرجّع **عدد البايتات** مش عدد الحروف، لأن النص متخزّن UTF-8.
الفهرسة كمان بترجّع بايت واحد، مش حرف كامل.

### مقارنة النصوص

```zvux
let a = "abc";
let b = "abc";
if (a == b) { print(1); }  // 1
```

**خطر شائع:** ما تكتبش `s[100]` على نص طوله 3؛ الفاحص وقت التشغيل هيقول
`index out of bounds` أو هيوقف البرنامج. دايمًا استخدم `len(s)` قبل الفهرسة.

---

## 8) المصفوفات

```zvux
let a = [10, 20, 30, 40];
print(len(a));     // 4
print(a[0]);       // 10
print(a[3]);       // 40

a[1] = 99;
print(a[1]);       // 99

let sum = 0;
for (let i = 0; i < len(a); i = i + 1) {
    sum = sum + a[i];
}
print(sum);        // 159  (بعد التعديل: 10+99+30+40)
```

قواعد:

- المصفوفة ليها طول ثابت وقت الإنشاء.
- `len(a)` بيرجّع عدد العناصر.
- الفهرسة من `0`.
- فيه فحص حدود وقت التشغيل بيمنع `a[-1]` و`a[len(a)]`.
- العناصر `i64`.

### مثال عملي: متوسط الدرجات

```zvux
let marks = [80, 65, 90, 72];
let total = 0;
for (let i = 0; i < len(marks); i = i + 1) {
    total = total + marks[i];
}
print("total=");
print(total);
print("avg=");
print(total / len(marks));
```

**تمرين 4:** اكتب دالة `max(a)` ترجّع أكبر عنصر في مصفوفة، وجرّبها على
`[4, 9, 2, 7]`.

---

## 9) الـ structs

```zvux
struct Point {
    x: i64,
    y: i64,
}

let p = Point { x: 10, y: 20 };
print(p.x);   // 10
print(p.y);   // 20

p.x = 33;
print(p.x);   // 33
```

قواعد:

- كل حقل `i64`.
- الـ literal بيكتب الحقول بالاسم.
- القراءة والكتابة بالنقطة `s.field`.
- الـ struct بيتخزّن في slots متجاورة، فالوصول له سريع.
- تقدر تعمل struct داخل دالة أو خارجها.

### مثال: مستطيل

```zvux
struct Rect { w: i64, h: i64 }
let box = Rect { w: 5, h: 3 };
print(box.w * box.h);  // 15
```

> لاحظ: تمرير struct كامل كمعامل لدالة مش مدعوم في الوقت ده، والعنوان
> `&box.field` كمان مش مدعوم. لو احتجت تعديل حقل من جوه دالة، خزّن القيمة في
> متغير عادي، عدّلها، وبعدين اكتبها في الحقل.

---

## 10) المؤشرات والذاكرة

### عنوان ومؤشر

```zvux
let x = 41;
let p = &x;
print(*p);   // 41

*p = 7;
print(x);    // 7
```

- `&x` بيرجّع عنوان المتغير.
- `*p` بيقرأ القيمة اللي العنوان بيشاور عليها.
- `*p = v` بيكتب قيمة جديدة.
- العنوان 64-بت.

### passing pointer لدالة

```zvux
fn bump(p: i64) -> i64 {
    *p = *p + 1;
    return *p;
}

let y = 5;
print(bump(&y));  // 6
print(y);         // 6
```

### `null`

```zvux
let n = null;
if (n == null) {
    print(1);
} else {
    print(0);
}
```

### الـ arena: `alloc` و`alloc_zero`

```zvux
let a = alloc(8);
*a = 42;
print(*a);        // 42

let b = alloc_zero(8);
print(*b);        // 0
```

- `alloc(n)` بيرجّع عنوان `n` بايت من منطقة ذاكرة محجوزة جوه البرنامج الناتج.
- `alloc_zero(n)` نفس الحاجة بس بيصفّر البايتات.
- مفيش `free`؛ الذاكرة بتتزاد بمؤشر بس (bump allocator).
- بكرة لو احتجت مساحة أكبر، اطلب نصيب أكبر من أول مرة.

> كل ده من غير libc. المترجم بيحجز BSS صفرية في الملف الناتج ويكتب مؤشر
> التخصيص في آخر 8 بايت من قطاع البيانات.

---

## 11) `Result` و`match`

```zvux
let r: Result[i64, i64] = Ok(5);

match (r) {
    Ok(x) => {
        print(x);
    }
    Err(e) => {
        print(e);
    }
}

print(unwrap(r));
```

 الطريقة:

- `Ok(v)` و`Err(e)` بيرجّعوا `Result`.
- `match` بيقسم على الحالتين ويربط المتغير بالـ payload.
- الـ payload بيتنسخ نسخة عميقة، فتعديل `x` جوه الفرع ما بيغيّرش `r`.
- `unwrap(r)` بيرجّع قيمة `Ok`، و`unwrap_err(e)` بيرجّع قيمة `Err`.

مثال كامل:

```zvux
let good: Result[i64, i64] = Ok(5);
let bad: Result[i64, i64] = Err(99);
print(unwrap(good));      // 5
print(unwrap_err(bad));   // 99
```

> إرجاع `Result` من دالة مش مدعوم حاليًا؛ استخدم المتغير المعلَن بالtype
> زي المثال ده، أو ارجع قيمة عادية وافحصها بنفسك.

---

## 12) الأخطاء: شكلها وإزاي تقرأها

كل المترجمات بيطلّعوا نفس الشكل:

```text
error at line 4:7 unknown variable
```

يعني: رقم السطر 4، العمود 7، والرسالة. أمثلة:

```zvux
let a = 1;
print(b);   // error at line 2:7 unknown variable
```

```zvux
const C = 1;
C = 2;      // error at line 2:1 cannot assign to const
```

```zvux
let a = [1, 2];
print(a[5]); // فحص الحدود وقت التشغيل
```

نصائح:

- لو شفت `unexpected token`، غالبًا قوس ناقص أو `}` ناقصة.
- لو `wrong argument count`، عدّ معاملات الدالة.
- لو `expected expression`، غالبًا كتبت عامل من غير قيمة بعده.

---

## 13) `import` مش كلمة في المترجم

الـ import بيحصل **وقت البناء** بس عن طريق `tools/zxbundle.sh`:

```bash
bash tools/zxbundle.sh main.zx -o bundled.zx
./build/zvux0 bundled.zx -o prog
```

 يعني المترجم نفسه ما عارفش `import`؛ السكربت بيوسّع الملف قبل الترجمة.
ده بيخلي المترجم صغير والبرنامج الناتج زيرو-تبعية.

---

## 14) تجميع لكل الأهداف

```bash
# x86-64
./build/zvux0 prog.zx -o prog

# self-host compiler (نفس لغة .zx)
./build/zvux2 prog.zx -o prog_self

# AArch64 ELF
./build/zvux-arm64 prog.zx -o prog.a64
qemu-aarch64-static prog.a64

# WebAssembly
./build/zvux-wasm prog.zx -o prog.wasm
# التشغيل بمضيف WASI خارج الريبو للاختبار فقط

# Windows PE32+
./build/zvux0 prog.zx -o prog.exe -t pe

# macOS Mach-O ARM64
./build/zvux-macho prog.zx -o prog.macho
```

> مفيش `-t wasm` أو `-t macho`؛ لكل هدف مترجم مستقل. ده أفضل من خلط
> الخلفيات في مترجم واحد.

---

## 15) مشروع صغير كامل: عدّاد كلمات ونقاط

```zvux
struct Score {
    name: i64,
    value: i64,
}

fn bump(p: i64) -> i64 {
    *p = *p + 1;
    return *p;
}

let nums = [3, 5, 7];
let scores = Score { name: 0, value: 0 };
let count = 0;

for (let i = 0; i < len(nums); i = i + 1) {
    print(nums[i]);
    bump(&count);
}
scores.value = count;

print("count=");
print(scores.value);
exit(0);
```

ده بيجمع بين المصفوفات والـ structs والمؤشرات والحلقات والدوال.

---

## 16) تمرينات وحلول

### تمرين 1 — short-circuit

المطلوب: اطبع `skip` لو `x == 0 && slow()`، و`run` غير كده.

```zvux
fn slow() -> i64 {
    print("slow\n");
    return 1;
}

let x = 0;
if (x == 0 && slow() == 1) {
    print("skip\n");
} else {
    print("run\n");
}
```

> لاحظ إن `slow()` هنا **هيتنادى** لأن `x == 0` صح، فالجهة اليسرى ما حسمتش
> النتيجة. لو عايز تتأكد من short-circuit، استخدم `x != 0 && slow() == 1`.

### تمرين 2 — جدول الضرب

```zvux
for (let i = 1; i <= 5; i = i + 1) {
    print(3 * i);
}
```

### تمرين 3 — Fibonacci

```zvux
fn fib(n: i64) -> i64 {
    if (n < 2) {
        return n;
    }
    return fib(n - 1) + fib(n - 2);
}

for (let i = 0; i < 8; i = i + 1) {
    print(fib(i));
}
```

المتوقع: `0 1 1 2 3 5 8 13` كل واحد في سطر.

### تمرين 4 — أكبر عنصر

المصفوفات ما بيتقبلوش كمعامل مباشر؛ مرّر عنوانها وطولها زي ما stdlib بيعمل:

```zvux
fn max(p: i64, n: i64) -> i64 {
    let best = get64(p, 0);
    let i = 1;
    while (i < n) {
        let v = get64(p, i * 8);
        if (v > best) {
            best = v;
        }
        i = i + 1;
    }
    return best;
}

let a = [4, 9, 2, 7];
print(max(&a, len(a)));  // 9
```

> `&a` بيرجّع عنوان بداية بيانات المصفوفة، وكل عنصر `i64` يعني 8 بايت.

---

## 17) Cheat sheet سريع

| المطلوب | الكود |
|---|---|
| متغير | `let x = 1;` |
| ثابت (compile-time) | `const C = 10;` |
| نص | `let s = "hi";` |
| طول نص/مصفوفة/slice | `len(s)` |
| بايت من نص | `s[1]` |
| مصفوفة | `let a = [1, 2];` |
| تعديل عنصر | `a[0] = 9;` |
| slice (جزء من مصفوفة) | `let sl = a[0:2]` |
| hex / binary | `0x2A` / `0b1010` |
| Result | `let r: Result[i64, i64] = Ok(7)` |
| فحص/قراءة Result | `is_ok(r)` / `unwrap(r)` |
| match على Result | `match (r) { Ok(x) => { } Err(e) => { } }` |
| struct | `struct P { x: i64 }` |
| literal struct | `let p = P { x: 1 };` |
| حقل | `p.x` |
| عنوان | `&x` |
| قيمة من عنوان | `*p` |
| كتابة لعنوان | `*p = 5;` |
| null | `let n = null;` |
| ذاكرة صفرية | `let p = alloc_zero(8);` |
| دالة | `fn f(a: i64) -> i64 { return a; }` |
| شرط | `if (a) { } else { }` |
| حلقة | `while (a) { }` / `for (let i=0; i<n; i=i+1) { }` |
| منطق | `&&` `||` `!` مع short-circuit |
| نتيجة خطأ | `error at line L:C <msg>` |

---

## 18) الخطوة الجاية بعد الكورس

1. شغّل كل الأمثلة على x86، وبعدين على AArch64 تحت qemu.
2. جرّب تعديل مثال الـ `Score` عشان يطبع النص مع القيمة.
3. اقرأ `M36_SELFHOST_AR.md` عشان تفهم إزاي المترجم الذاتي بقى يولّد كل الميزات، وبعدين `M35_SELFHOST_AR.md` للمرحلة اللي قبلها.
4. اقرأ `ZVUX_HANDBOOK_AR.md` للشرح المعماري التفصيلي.
5. لو حابب تساهم، ابدأ باختبار جديد في `tests/` واربطه في `tests/run.sh`.

بالتوفيق، وإذا حصل خطأ، ابعت لي شكل الخطأ ورقم السطر وهنفكّه سوا.
