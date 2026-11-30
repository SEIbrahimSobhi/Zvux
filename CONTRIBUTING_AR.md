# مساهمة في Zvux (بالعربي المصري)

## القواعد الذهبية

1. مفيش TODO stubs ولا دوال وهمية. أي ميزة تُسجَّل لازم يكون ليها اختبار شغّال.
2. مفيش ملفات مصدر بلغات تانية في GitHub. المسموح: `.zx`، `.asm`، Bash، Make،
  /docs، وSVG. التوكن بتاع GitHub يُستخدم في أمر الـ push فقط، وما يتكتبش في
   أي ملف أو في `.git/config`.
3. البرامج الناتجة لازم تفضل zero-dependency: من غير libc أو linker أو LLVM/GCC/Clang.
4. التشغيل الفعلي على Windows/macOS ما يتقالش غير بعد تجربة حقيقية؛ PE وMach-O
   عندنا فحص هيكل بس لحد ما تجربهم أنت.

## إزاي تضيف اختبار؟

1. اكتب `tests/<name>.zx` (بدون import غريب؛ الـ import يتوسّع بـ `tools/zxbundle.sh`).
2. ضيف سطر `expect_ok` في `tests/run.sh`، ولو الاختبار على ARM/WASM/Mach-O ضيف
   القطعة المناسبة في نفس الملف والـ target في `Makefile`.
3. شغّل:

```bash
make test && make test-a64 && make test-wasm && make test-macos
```

4. لو غيّرت `bootstrap/stage0.asm`، اتأكد إن نقطة الثبات سليمة:

```bash
qemu-x86_64-static ./build/zvux0 bootstrap/compiler.zx -o /tmp/zvux1
qemu-x86_64-static /tmp/zvux1 bootstrap/compiler.zx -o /tmp/zvux2
qemu-x86_64-static /tmp/zvux2 bootstrap/compiler.zx -o /tmp/zvux3
cmp /tmp/zvux2 /tmp/zvux3
```

## قبل الـ push

```bash
grep -rIl -E 'gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}' --exclude-dir=.git .
```

الناتج لازم يكون فاضي.
