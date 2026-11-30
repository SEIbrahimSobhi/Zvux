# سجل التغييرات — Zvux

كل الكلام هنا بالعربي المصري. الأرقام بين القوسين هي عدد الاختبارات الناجحة
في `make test` في الوقت ده.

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
