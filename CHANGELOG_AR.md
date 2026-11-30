# سجل التغييرات — Zvux

كل الكلام هنا بالعربي المصري. الأرقام بين القوسين هي عدد الاختبارات الناجحة
في `make test` في الوقت ده.

## v1.7.0 — M33: arena على ARM64/Mach-O، وprint نص متطابق (92/92)

- **M33 — `alloc`/`alloc_zero` على ARM64 وMach-O**: كانا شغالين على x86 وWASM
  بس. دلوقتي كل الخلفيات الأصلية بتولّد نفس bump allocator: مؤشّر التخصيص
  اتخزّن في آخر 8 بايت من data segment، والـ writer بيهيّئه لبداية منطقة BSS
  بحجم 1 MiB مضمونة صفر (PT_LOAD بـ `p_memsz > p_filesz` في ELF، و__`DATA`
  بـ `vmsize > filesize` في Mach-O). كود التخصيص بيقرأ المؤشّر، يزوده بالحجم،
  يقرّبه لأقرب 8 بايت، ويكتبه مرة تانية؛ `alloc_zero` كمان بيصفّر البايتات.
- **توحيد `print` للنصوص**: ARM64 وMach-O كانوا بيكتبوا النص من غير سطر جديد،
  بينما x86 وWASM كانوا بيضيفوا `\n`. اتحطّ write تانية للـ newline بعد النص،
  فبقى شكل الإخراج متطابق على كل الأهداف. اختبار AArch64 `m12_arm64_data`
  اتحدّث للمخرج الجديد.
- **اختبار جديد `tests/m33_alloc.zx`**: بيتشغّل على x86 وself-host وARM64،
  ويتفحّص هيكليًا على Mach-O وWASM. عدد فحوصات `make test` بقى 92.
- **تحقّقات**: `make clean && make && make test` → `passed=92 failed=0`؛
  `make test-a64` و`make test-wasm` و`make test-macos` نجحوا؛ نقطة الثبات
  `zvux2 == zvux3` سليمة؛ خمسة seeds للفوضى × 80 حالة = 400 حالة كلها نجحت؛
  `readelf -d build/zvux2` لسه بيقول مفيش dynamic section.

## v1.6.0 — M27–M29 + M32: مؤشرات على كل الأهداف، أخطاء موحّدة، فوضى أوسع، unary minus (89/89)

- **M27 — تشخيص موحّد على كل المعماريات**: شكل الخطأ `error at line L:C <msg>`
  بقى هو نفسه في Stage-0 والمترجم الذاتي وخلفيات ARM64 وWASM وMach-O. اختبار
  واحد `tests/m27_diag.zx` بيُجبر الخمسة يطلّعوا `error at line 4:7 unknown variable`.
- **إصلاح خلل كامن في المترجم الذاتي**: المتغيّرات النصية كانت بتضيع طولها بعد
  إعادة التعيين؛ اتخزّن الطول في `set_strlen`/`get_strlen` واتوسّع سياق المترجم
  لـ`alloc(1024)`. كمان Stage-0 كان بيرفض `s = "LONG"`؛ اتنظّم في `parse_assign`.
- **إصلاح خلل الـ short-circuit في المترجم الذاتي**: كان بيولّد `0F 94` (`setz`)
  بدل `0F 95` (`setnz`)، فكانت نتيجة `&&`/`||` مقلوبة. نقطة الثبات
  `zvux2 == zvux3` سليمة، و`tests/m7_shortcircuit.zx` بيتشغّل على zvux0/zvux1/zvux2/zvux3.
- **M28 — مؤشرات على ARM64 وMach-O وWASM**: `&x` و`*p` و`*p = v` و`null` بقوا
  مدعومين على الخلفيات التلاثة بنفس دلالات x86 (خلايا 64-بت). في WASM اتعمل
  mirrors للمتغيّرات في linear memory عند `16384 + slot*8` مع bump allocator
  صغير جوه الكود المولّد؛ مفيش libc ولا JS glue. `alloc` و`alloc_zero` شغالين.
- **M29 — فوضى أوسع**: `tests/fuzz.sh` بقى بيعمل 15 شكل تعبير و17 شكل جسم،
  مع short-circuit وتأثيرات جانبية ونصوص ودوال. خمسة seeds × 80 حالة = 400
  حالة، كلها `passed=80 failed=0`.
- **M32 — unary minus على كل الخلفيات**: `-42` و`-x` و`-(a+b)` بقوا مقبولين
  في x86 والمترجم الذاتي (كانوا شغالين بس على ARM/WASM). الاختبار الموحّد
  `tests/m32_unary_minus.zx` بيطلع نفس السبع قيم على الخمسة أهداف، ودخل في
  قواعد الفوضى كمان.
- **تحقّق WASM فعلي**: استخدمنا مضيف WebAssembly محلي (Node، للاختبار بس مش
  تبعية للمشروع) وشغّلنا كل اختبارات WASM؛ المخرجات مطابقة لـ x86، including
  `tests/m28_ptr_wasm.zx`.
- عدّاد الاختبارات: `make test` → `passed=89 failed=0` (كان 76 في v1.5.0).

## v1.5.0 — M26: توحيد الأخطاء + فحص فوضى (76/76)

- المترجم الذاتي (`bootstrap/compiler.zx`) بقى بيطبع نفس شكل أخطاء Stage-0:
  `zvux: error at line L:C <message>` بدل رسالة مجرّدة. الصف والعمود اتخزّنوا
  في كل توكن (`tok field 3`)، واتصحّح مكان خطأ الـ lexer (`@` مثلًا) بدل ما
  كان بيطلع `line 1:1` دايمًا.
- مصفوفة التوكنات في المترجم الذاتي كبرت من 12,500 لـ15,000 توكن، لأن الملف
  نفسه بقى 12.8k توكن بعد الإضافات؛ نقطة الثبات `zvux2 == zvux3` لسه سليمة.
- اختبار فوضى حتمي `tests/fuzz.sh` (Bash فقط): بيولّد برامج عشوائية من قواعد
  ثابتة بالـ seed، ويقارن Stage-0 بالمترجم الذاتي في ثلاث حاجات: مفيش crash
  أو hang، نفس قرار القبول/الرفض، ونفس `line:col` والرسالة، ونفس مخرجات
  البرنامج الناتج. شغّال عبر `make fuzz`.
- `make bench N=5` اتسجّل كـ baseline تحت qemu (0.028–0.036 ms). تقليل
  syscalls في `print` **اتأجّل عن قصد**: قياس qemu مش موثوق، وتغيير الـ runtime
  المولّد هيخطر الـ 76 اختبار ونقطة الثبات؛ محتاج جهازك للقياس قبل التعديل.
- الـ CI ضاف خطوة `make fuzz FUZZ_N=60`.

## v1.4.0 — M24: structs على كل المعماريات (76/76)

- `struct Name { field: i64, ... }` بقى مدعوم في `bootstrap/arm64.zx`،
  `bootstrap/wasm.zx` و`bootstrap/macho.zx` مثل ما كان مدعوم في x86 من M3.
  الحقول `i64` فقط، والكتابة/القراءة `p.x` و`p.x = value` شغالة.
- إصلاح خلل قديم في `bootstrap/stage0.asm` كان بيخلّي `a - f() + b` تتحسب
  غلط: أولوية العمليات كانت بتتخزّن في `r12` اللي `parse_primary` بيكتب عليه.
  بقت متخزّنة على الستاك.
- إصلاح خلل ثانٍ في literal الـ structs: كانت قيم الحقول بتتكتب في مكان غلط
  لو قيمة حقل قرأت حقل من struct تاني، لأن `G_EXTRA_A/B` كانوا اتنكتبوا.
  بقى للـ literal slot خاصّين: `G_LIT_STRUCT` و`G_LIT_BASE`.
- WASM: `let q = Pair { ... }` كان بيولّد `local.set` من غير قيمة على الستاك؛
  اتنظّم. Mach-O: entry offset رجع لـ ctx+232 عشان ما يتقاطعش مع ctx+224.
- اختبار موحّد `tests/m24_struct.zx` على x86 وAArch64 (تنفيذ فعلي) وWASM
  وMach-O (فحص هيكل فقط).

## v1.3.0 — M21: حسابات 64-بت على x86 (72/72)

- `+ - * & | ^ << >> ~` والـ print بقوا REX.W (64-بت). `/` و`%` لسه 32-بت
  عن قصد عشان ثبات الـ stdlib.
- `stdlib/rand.zx` يمسح حالة xorshift32 بـ `& 4294967295`.
- إصلاح تراكب slot في مولّد Mach-O.
- نقطة الثبات `zvux2 == zvux3` لسه سليمة.

## v1.2.0 — M10–M20

- unary operators، معرّفات UTF-8، semicolons اختيارية، PE32+، Result،
  ملفات، AArch64، WASM، Result/Match، أخطاء أفضل، functions على ARM/WASM،
  bounds checks، `for`، وbitwise/shifts على ARM/WASM.

## v1.1.0 — M7–M9

- `&&`/`||` بـ short-circuit، `match` على Result، فحص حدود المصفوفات،
  hex/binary literals، توسيع سقف الدوال، stdlib نقية بـ Zvux وأداة `import`.

## v1.0.0 — M1–M6

- Stage-0 مكتوب بـ NASM نظيف، يولّد ELF64 من غير linker/libc/LLVM/GCC.
- مترجم ذاتي الاستضافة `bootstrap/compiler.zx` ونقطة ثبات `zvux2 == zvux3`.
