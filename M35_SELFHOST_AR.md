# M35 — توسيع المترجم الذاتي نفسه (تقرير تقني بالعربي)

> ده الملف التقني التاني اللي اطلب في الجولة دي. الأول `LEARN_ZVUX_AR.md` كورس
> تعليم اللغة، وده تقرير هندسي بيشرح إزاي المترجم الذاتي `bootstrap/compiler.zx`
> بقى قادر يولّد نفس ميزات Stage-0 من غير ما يكسر نقطة الثبات.
> الحالة: **مكتمل ومُتحقّق منه** — الإصدار `v1.9.0`، و`make test` بيدي
> `passed=107 failed=0`.

---

## 1) ليه M35 مهم أصلاً؟

Stage-0 (`bootstrap/stage0.asm`) مترجم assembly نقي، وبيولّد الكود كله بنفسه:
مصفوفات، structs، مؤشرات، arena، Result، match، hex/binary literals، تشخيص موحّد.

المترجم الذاتي (`bootstrap/compiler.zx`) مكتوب بلغة Zvux نفسه، وبيترجم نسخته:
`zvux0 → zvux1 → zvux2 → zvux3`. المشكلة إنه كان بيشتغل على "Zvux Core" بس:
حسابات، نصوص، متغيرات نصوص، دوال، حلقات، short-circuit، unary minus.

يعني كان فيه انفصام:

- تكتب `let a = [1,2]` وتترجمه بـ `zvux0` → شغال.
- تكتب نفس السطر وتترجمه بـ `zvux2` → `expected expression`.

M35 بيقفل الفجوة دي لجزء كبير من اللغة: **المصفوفات، مؤشراتها، string indexing،
الـ structs، المؤشرات، `null`، و`alloc_zero`، وفحص الحدود وقت التشغيل.**

---

## 2) القاعدة الذهبية: fixed point

أي تعديل على `compiler.zx` لازم يفضل بعده:

```bash
qemu-x86_64-static ./build/zvux0 bootstrap/compiler.zx -o build/zvux1
qemu-x86_64-static ./build/zvux1 bootstrap/compiler.zx -o build/zvux2
qemu-x86_64-static ./build/zvux2 bootstrap/compiler.zx -o build/zvux3
cmp -s build/zvux2 build/zvux3 && echo fixed-point-ok
```

السبب إن `zvux2` و`zvux3` لازم يكونوا بايت-ببايت متطابقين. لو اختلفوا، معناها
المترجم بعد ما اتوسّع ما عارفش يترجم الكود الجديد اللي استخدمه في نفسه. عشان
كده كل كود M35 اتبنى بـ **scalar فقط**: `let` عادي، `get32/put32`، `get64/put64`،
دوال، `if/while/for`. ما استخدمتش في كود المترجم نفسه أي مصفوفة أو struct أو
مؤشر أو `alloc_zero`، حتى وهو بيولّد تعليمات تدعمهم.

> دي مش قلة في الإمكانيات؛ دي هندسة bootstrap. بعد ما الميزة تتولّد وتثبت،
> نقدر نعيد كتابة أجزاء من المترجم باستخدامها في مرحلة منفصلة.

---

## 3) خريطة المترجم الذاتي قبل M35

### 3.1) التوكنات

التوكن 16 بايت:

| الحقل | الإزاحة | المعنى |
|---|---:|---|
| kind | +0 | رقم النوع |
| val | +4 | عدد أو hash الاسم أو إزاحة النص في الـ data |
| aux | +8 | طول النص للـ STR |
| line/col | +12 | `line*100000 + col` للتشخيص |

أنواع مهمة:

```text
28 [   29 ]   26 &   23 &&   13 *   27 .   10 :   6 {   7 }   9 ,
100 let  101 print  102 exit  103 return  104 if  105 else
106 while  107 for  108 fn  111 len
```

`[` و`]` و`&` و`*` و`.` كانوا متعرفين في الـ lexer من قبل، بس الـ parser ما كانش
بيعمل بيهم حاجة. كمان كان فيه إشارات semicolon insertion بتعترف بـ `]` كنهاية
جملة — أثر قديم يوضّح إن التصميم كان متوقّع المصفوفات من البداية.

### 3.2) الـ ctx

`ctx` allocation حجمه 1024 بايت. أهم الإزاحات:

| الإزاحة | المعنى |
|---:|---|
| 0 | عدد التوكنات |
| 4 | موضع التوكن الحالي |
| 8 | مصفوفة التوكنات (25000 توكن) |
| 12 | طول الكود المولّد |
| 16 | مخزن الكود |
| 20 | طول الـ data |
| 24 | مخزن الـ data |
| 28 | عدد الدوال |
| 32 | جدول الدوال |
| 36 | عدد الـ patches |
| 40 | جدول الـ patches |
| 64 | رقم الـ slot الجاي |
| 68 | جدول المتغيرات المحلية |
| 72 | عدد المحليات |
| 88 | جدول الـ labels |
| 104 | قناة جانبية مؤقتة لطول النص |
| 400 + slot*4 | طول النص لكل متغير |

المساحات الفاضلة اللي استخدمناها للميزات الجديدة: `112–299` و`312–399` و`656+`.

### 3.3) الـ slots

كل متغير محلي له slot. الـ displacement بتاعه:

```text
d = (slot + 1) * 8
mov rax, [rbp - d]     ; 48 8B 85 <0-d>
mov [rbp - d], rax     ; 48 89 85 <0-d>
```

الـ prologue كان بيحجز 256 بايت (32 slot)، واتكبّر لـ512 بايت (64 slot) عشان
الـ literals المركّبة تحتاج slots متجاورة.

---

## 4) إيه اللي اتضاف في M35 بالتفصيل؟

### 4.1) جداول بيانات جديدة بجانب الـ ctx

نفس فكرة `set_strlen/get_strlen`، بس أوسع:

- **type[slot]** — نوع المتغير: عدد، نص، مصفوفة، مؤشر، struct.
- **aux[slot]** — الطول أو رقم الـ struct أو الإزاحة الأساسية.
- **base[slot]** — إزاحة أول عنصر في المصفوفة/الـ struct.
- **struct table** — اسم الـ struct وحقوله (hash لكل حقل + إزاحته).
- **bounds message** — نص `index out of bounds\n` في الـ data، بيُضاف مرة واحدة
  عند أول فاحص حدود ويُشار إليه بعنوان محسوب عبر patch.

كلها UTF-8 عادي، ومتخزّنة في `put32/put64` على الـ ctx. السبب إن `parse_expr`
بتستدعي نفسها recursive، فأي حاجة محفوظة في register زي `rbx` أو `r12` ممكن
تضيع. الـ ctx هو المكان الآمن.

### 4.2) المصفوفات

#### literal

```zvux
let a = [10, 20, 30]
```

الـ parser بيعمل pre-scan من بعد `[`، بيحسب عدد الفواصل على أعلى مستوى مع
احترام الأقواس المتداخلة، وبعدين بيحجز slots متجاورة:

```text
base = -8 * (slot_count + count)
element k → [rbp + base + 8*k]
```

لكل عنصر بيطلّع:

```asm
B8 <imm32>            ; mov eax, value
48 89 85 <disp32>     ; mov [rbp+disp], rax
```

وفي الآخر:

```asm
48 8D 85 <base>       ; lea rax,[rbp+base]
```

ويحفظ في الـ metadata: النوع = array، والطول = count، والقاعدة = base.

#### القراءة والكتابة

`a[i]` بيحفظ الـ metadata في الـ ctx قبل ما يحلّل `i`، ثم:

```asm
85 C0                 ; test eax,eax
0F 88 <rel32>         ; js  bounds
3D <len32>            ; cmp eax,len
0F 83 <rel32>         ; jae bounds
50                    ; push index
48 8D 85 <base>       ; lea rax,[rbp+base]
59                    ; pop rcx
48 C1 E1 03           ; shl rcx,3
48 01 C8              ; add rax,rcx
8B 00                 ; mov eax,[rax]
```

الكتابة نفس الفكرة بس بـ `89 10` (`mov [rax],edx`).

#### فحص الحدود

الـ bounds routine بيتولّد مرة واحدة:

```asm
55                  push rbp
48 89 E5            mov rbp,rsp
48 83 EC 20         sub rsp,32
48 C7 C6 <addr32>   mov rsi, msg_addr   ; write(1, msg, 20)
BA 14 00 00 00      mov edx,20
BF 01 00 00 00      mov edi,1
B8 01 00 00 00      mov eax,1
0F 05               syscall             ; write
B8 03 00 00 00      mov eax,3
89 C7               mov edi,eax
B8 3C 00 00 00      mov eax,60
0F 05               syscall             ; exit(3)
C9 C3               leave; ret
```

الرسالة `index out of bounds\n` تتضاف للـ data مرة واحدة. كل فاحص بيقفز للروتين
عبر patch، فالعنوان مش hardcoded. الروتين بيتولّد في label محجوز بعد دوال المستخدم،
ومفيش استدعاء لأي دالة طباعة جوه البرنامج الناتج.

### 4.3) string indexing و`len(s)`

النص متخزّن كبايتات. `s[i]` بيحسب `address + i` ويقرأ بايت واحد:

```asm
48 0F B6 00         ; movzx rax, byte [rax]
```

`len(s)` بيرجّع الطول المخزّن في `strlen[slot]`، و`len("literal")` بيرجّع
`tok.aux`. كده `print(s)` و`s[i]` و`len(s)` بقوا متطابقين بين x86 وself-host.

### 4.4) الـ structs

#### registration

قبل أي parse، المترجم بيمشي على التوكنات وبيسجّل كل:

```zvux
struct Name { f1: i64, f2: i64 }
```

في جدول: اسم الـ struct (hash) وعدد الحقول ولكل حقل hash وإزاحته `8*index`.
الأنواع بعد `:` بتتقرأ بس مش بتتcheck — نفس سلوك Stage-0.

#### literal ووصول

```zvux
let p = Point { x: 10, y: 20 }
print(p.x)
p.x = 33
```

الـ literal بيحجز slots بعدد الحقول، بيحفظ struct index وbase في الـ ctx قبل
كل `parse_expr` (عشان الـ recursive calls ما تبوّظهمش)، ويكتب كل حقل في
`base + 8*i`. القراءة `48 8B 85 <disp>` والكتابة `48 89 85 <disp>`.

### 4.5) المؤشرات و`null` و`alloc_zero`

- `&x` → `lea rax,[rbp-d]`، النوع = ptr.
- `*p` → حلّل `p` ثم `8B 00` (`mov eax,[rax]`).
- `*p = v` → احسب `v` في `edx`، حمّل `p` في `rax`، اكتب `89 10`.
- `null` → `B8 00 00 00 00`، النوع = ptr.
- `alloc(n)` اتظبط يحافظ على الـ bump pointer 64-بت بدل ما يقتطعه لـ32.
- `alloc_zero(n)` اتضاف بنفس حساب الـ bump + `rep stosb` لتصفير `n` بايت.

الـ bump pointer متخزّن في أول 8 بايت من الـ data، و`write_elf` بيهيّئه لـ
`align16(datalen) + 0x800000`.

### 4.6) تحسينات صغيرة تانية

- الـ prologue كبر لـ512 بايت، والـ ctx كبر لـ2048 بايت عشان جداول الأنواع
  والقواعد الجديدة (`type` عند 656، `aux` عند 912، `base` عند 1168).
- `alloc_zero` اتنولّد inline في `emit_builtin`، وروتين فحص الحدود الوحيد اتضاف
  في label محجوز بعد الدوال. مفيش helper externals.
- الـ patches كلها بقت تستخدم `new_patch/resolve_patches`، مفيش عناوين hardcoded.
- الـ metadata بتتصفّر في بداية كل دالة، عشان slot رقم 3 في دالة ما يورّثش
  نوعه لدالة تانية.

---

## 5) الاختبارات الجديدة

| الملف | اللي بيختبره | المخرج |
|---|---|---|
| `tests/m35_self_array.zx` | literal + index + store + len + sum | `4/10/40/99/179` |
| `tests/m35_self_struct.zx` | struct + literal + field read/write | `10/20/33` |
| `tests/m35_self_ptr.zx` | &x, *p, call mutation, null, alloc_zero, alloc | `41/7/8/8/0/42/9/1` |
| `tests/m35_self_bounds.zx` | فحص الحدود | `10/30/index out of bounds`, exit 3 |
| `tests/m34_str_var.zx` | string indexing عبر self-host | `ab/LONG/79` |

الخمسة اتضافت لـ `expect_ok_selfhost` في `tests/run.sh`.

---

## 6) التحقق النهائي

> كل الأوامر دي اتنفّذت فعليًا على بيئة التطوير (x86-64 تحت qemu)، والنتائج
> في الجدول بعد الكود.

```bash
make clean && make && make test
make test-selfhost
make test-a64 && make test-wasm && make test-macos
bash tests/check_pe.sh build/m5_pe.exe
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

النتائج الفعلية:

| الفحص | النتيجة |
|---|---|
| `make clean && make && make test` | `passed=107 failed=0` |
| `make test-selfhost` | خمسة اختبارات self-host كلها PASS |
| `make test-a64` | كل اختبارات AArch64 تحت qemu نجحت |
| `make test-wasm` | كل فحوصات wasm32 + WASI الهيكلية نجحت |
| `make test-macos` | كل فحوصات Mach-O الهيكلية نجحت |
| `tests/check_pe.sh build/m5_pe.exe` | `PE32+ structure OK` |
| `zvux2`/`zvux3` | `fixed-point-ok` (بايت-ببايت) |
| `readelf -d build/zvux2` | `static-ok` (مفيش dynamic section) |
| فوضى 5 seeds × 80 | `passed=80 failed=0` في كل seed = 400 حالة |
| تشغيل WASM فعلي بمضيف Node في `/tmp` | ستة برامج مطابقة لمخرجات x86 |

فحوصات النظافة: مفيش TODO/stub، مفيش حروف غير عربية أو صينية في الملفين
الجديدين، وكل أمثلة الكورس اترجمت بـ `zvux0` ماعدا الأمثلة المقصود بها إظهار خطأ.

---

## 7) اللي لسه ناقص بعد M35 عن قصد

1. **slices** بصيغة `a[lo:hi]` في self-host.
2. **`Result` و`match`** في self-host.
3. **`const`** وتشخيص التعديل عليه.
4. **hex/binary literals** وتyped `let`.
5. **تشغيل حقيقي** على Windows وmacOS محتاج جهازك.
6. **benchmark حقيقي** قبل أي تغيير في syscalls الـ print.

دي خطة M36/M37، مش عيوب مخفية.

---

## 8) النظام اللي بنمشي عليه بعد كده

كل milestone له أربع بوابات:

1. **كود** — ملف أو ملفات مملوكة لوكلاء منفصلين، مفيش تحرير متزامن لنفس الملف.
2. **اختبار** — كل ميزة ليها اختبار ومخرج متوقع، واختبار self-host لو الميزة في المترجم.
3. **تحقق** — بناء نظيف، كل الخلفيات، fixed point، ربط ثابت، فوضى 400 حالة.
4. **توثيق ونشر** — changelog وroadmap وREADME وcourse، ثم commit وتاج وpush بالتوكن المؤقت.

مفيش خطوة "خلصت" قبل البوابة بتاعتها.
