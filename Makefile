# ZVUX build file (M1-M21 regressions included)
# On x86-64 Kali: everything runs natively.
# On other hosts (e.g. this ARM64 sandbox): qemu-user-static is used for tests.

ARCH := $(shell uname -m)
ifeq ($(ARCH),x86_64)
RUN :=
else
RUN := qemu-x86_64-static
endif

N ?= 3

.PHONY: all test test-selfhost test-a64 test-wasm test-macos fuzz bench bundle inspect inspect-m2 inspect-m3 inspect-m4 inspect-m5 inspect-m6 clean

all: build/zvux0 build/zvux-arm64 build/zvux-wasm build/zvux-macho build/m21_x86_64bit

build/zvux0: bootstrap/stage0.asm
	mkdir -p build
	nasm -fbin bootstrap/stage0.asm -o build/zvux0
	chmod +x build/zvux0

test: build/zvux0
	bash tests/run.sh

build/m21_x86_64bit: build/zvux0 tests/m21_x86_64bit.zx
	mkdir -p build
	$(RUN) ./build/zvux0 tests/m21_x86_64bit.zx -o build/m21_x86_64bit
	chmod +x build/m21_x86_64bit

build/zvux-arm64: bootstrap/arm64.zx build/zvux0
	mkdir -p build
	$(RUN) ./build/zvux0 bootstrap/arm64.zx -o build/zvux-arm64
	chmod +x build/zvux-arm64

build/zvux-macho: bootstrap/macho.zx build/zvux0
	mkdir -p build
	$(RUN) ./build/zvux0 bootstrap/macho.zx -o build/zvux-macho
	chmod +x build/zvux-macho

build/m19_macho.macho: build/zvux-macho tests/m19_macho.zx
	$(RUN) ./build/zvux-macho tests/m19_macho.zx -o build/m19_macho.macho
	bash tests/check_macho.sh build/m19_macho.macho

build/m24_struct.macho: build/zvux-macho tests/m24_struct.zx
	$(RUN) ./build/zvux-macho tests/m24_struct.zx -o build/m24_struct.macho
	bash tests/check_macho.sh build/m24_struct.macho

build/m28_ptr_arm.macho: build/zvux-macho tests/m28_ptr_arm.zx
	$(RUN) ./build/zvux-macho tests/m28_ptr_arm.zx -o build/m28_ptr_arm.macho
	bash tests/check_macho.sh build/m28_ptr_arm.macho

build/m32_unary_minus.macho: build/zvux-macho tests/m32_unary_minus.zx
	$(RUN) ./build/zvux-macho tests/m32_unary_minus.zx -o build/m32_unary_minus.macho
	bash tests/check_macho.sh build/m32_unary_minus.macho

build/m33_alloc.macho: build/zvux-macho tests/m33_alloc.zx
	$(RUN) ./build/zvux-macho tests/m33_alloc.zx -o build/m33_alloc.macho
	bash tests/check_macho.sh build/m33_alloc.macho

build/m34_str_var.macho: build/zvux-macho tests/m34_str_var.zx
	$(RUN) ./build/zvux-macho tests/m34_str_var.zx -o build/m34_str_var.macho
	bash tests/check_macho.sh build/m34_str_var.macho

build/m34_shortcircuit_fn.macho: build/zvux-macho tests/m34_shortcircuit_fn.zx
	$(RUN) ./build/zvux-macho tests/m34_shortcircuit_fn.zx -o build/m34_shortcircuit_fn.macho
	bash tests/check_macho.sh build/m34_shortcircuit_fn.macho

test-macos: build/m19_macho.macho build/m24_struct.macho build/m28_ptr_arm.macho build/m32_unary_minus.macho build/m33_alloc.macho build/m34_str_var.macho build/m34_shortcircuit_fn.macho
	bash tests/check_macho.sh build/m19_macho.macho
	bash tests/check_macho.sh build/m24_struct.macho
	bash tests/check_macho.sh build/m28_ptr_arm.macho
	bash tests/check_macho.sh build/m32_unary_minus.macho
	bash tests/check_macho.sh build/m33_alloc.macho
	bash tests/check_macho.sh build/m34_str_var.macho
	bash tests/check_macho.sh build/m34_shortcircuit_fn.macho

build/m11_arm64.a64: build/zvux-arm64 tests/m11_arm64.zx
	$(RUN) ./build/zvux-arm64 tests/m11_arm64.zx -o build/m11_arm64.a64
	chmod +x build/m11_arm64.a64

build/m12_arm64_data.a64: build/zvux-arm64 tests/m12_arm64_data.zx
	$(RUN) ./build/zvux-arm64 tests/m12_arm64_data.zx -o build/m12_arm64_data.a64
	chmod +x build/m12_arm64_data.a64

build/m16_arm64_fn.a64: build/zvux-arm64 tests/m16_arm64_fn.zx
	$(RUN) ./build/zvux-arm64 tests/m16_arm64_fn.zx -o build/m16_arm64_fn.a64
	chmod +x build/m16_arm64_fn.a64

build/m17_bounds.a64: build/zvux-arm64 tests/m17_bounds.zx
	$(RUN) ./build/zvux-arm64 tests/m17_bounds.zx -o build/m17_bounds.a64
	chmod +x build/m17_bounds.a64

build/m18_for.a64: build/zvux-arm64 tests/m18_for.zx
	$(RUN) ./build/zvux-arm64 tests/m18_for.zx -o build/m18_for.a64
	chmod +x build/m18_for.a64

build/m20_bitwise.a64: build/zvux-arm64 tests/m20_bitwise.zx
	$(RUN) ./build/zvux-arm64 tests/m20_bitwise.zx -o build/m20_bitwise.a64
	chmod +x build/m20_bitwise.a64

build/m28_ptr_arm.a64: build/zvux-arm64 tests/m28_ptr_arm.zx
	$(RUN) ./build/zvux-arm64 tests/m28_ptr_arm.zx -o build/m28_ptr_arm.a64
	chmod +x build/m28_ptr_arm.a64

build/m32_unary_minus.a64: build/zvux-arm64 tests/m32_unary_minus.zx
	$(RUN) ./build/zvux-arm64 tests/m32_unary_minus.zx -o build/m32_unary_minus.a64
	chmod +x build/m32_unary_minus.a64

build/m33_alloc.a64: build/zvux-arm64 tests/m33_alloc.zx
	$(RUN) ./build/zvux-arm64 tests/m33_alloc.zx -o build/m33_alloc.a64
	chmod +x build/m33_alloc.a64

build/m34_str_var.a64: build/zvux-arm64 tests/m34_str_var.zx
	$(RUN) ./build/zvux-arm64 tests/m34_str_var.zx -o build/m34_str_var.a64
	chmod +x build/m34_str_var.a64

build/m34_shortcircuit_fn.a64: build/zvux-arm64 tests/m34_shortcircuit_fn.zx
	$(RUN) ./build/zvux-arm64 tests/m34_shortcircuit_fn.zx -o build/m34_shortcircuit_fn.a64
	chmod +x build/m34_shortcircuit_fn.a64

test-a64: build/m11_arm64.a64 build/m12_arm64_data.a64 build/m16_arm64_fn.a64 build/m17_bounds.a64 build/m28_ptr_arm.a64 build/m32_unary_minus.a64 build/m33_alloc.a64 build/m34_str_var.a64 build/m34_shortcircuit_fn.a64
	qemu-aarch64-static build/m11_arm64.a64
	qemu-aarch64-static build/m12_arm64_data.a64
	qemu-aarch64-static build/m16_arm64_fn.a64
	qemu-aarch64-static build/m28_ptr_arm.a64
	qemu-aarch64-static build/m32_unary_minus.a64
	qemu-aarch64-static build/m33_alloc.a64
	qemu-aarch64-static build/m34_str_var.a64
	qemu-aarch64-static build/m34_shortcircuit_fn.a64

build/zvux-wasm: bootstrap/wasm.zx build/zvux0
	mkdir -p build
	$(RUN) ./build/zvux0 bootstrap/wasm.zx -o build/zvux-wasm
	chmod +x build/zvux-wasm

build/m13_wasm.wasm: build/zvux-wasm tests/m13_wasm.zx
	$(RUN) ./build/zvux-wasm tests/m13_wasm.zx -o build/m13_wasm.wasm

build/m14_wasm_data.wasm: build/zvux-wasm tests/m14_wasm_data.zx
	$(RUN) ./build/zvux-wasm tests/m14_wasm_data.zx -o build/m14_wasm_data.wasm

build/m15_wasm_fn.wasm: build/zvux-wasm tests/m15_wasm_fn.zx
	$(RUN) ./build/zvux-wasm tests/m15_wasm_fn.zx -o build/m15_wasm_fn.wasm

build/m17_bounds.wasm: build/zvux-wasm tests/m17_bounds.zx
	$(RUN) ./build/zvux-wasm tests/m17_bounds.zx -o build/m17_bounds.wasm

build/m18_for.wasm: build/zvux-wasm tests/m18_for.zx
	$(RUN) ./build/zvux-wasm tests/m18_for.zx -o build/m18_for.wasm

build/m20_bitwise.wasm: build/zvux-wasm tests/m20_bitwise.zx
	$(RUN) ./build/zvux-wasm tests/m20_bitwise.zx -o build/m20_bitwise.wasm

build/m24_struct.wasm: build/zvux-wasm tests/m24_struct.zx
	$(RUN) ./build/zvux-wasm tests/m24_struct.zx -o build/m24_struct.wasm

build/m28_ptr_wasm.wasm: build/zvux-wasm tests/m28_ptr_wasm.zx
	$(RUN) ./build/zvux-wasm tests/m28_ptr_wasm.zx -o build/m28_ptr_wasm.wasm

build/m32_unary_minus.wasm: build/zvux-wasm tests/m32_unary_minus.zx
	$(RUN) ./build/zvux-wasm tests/m32_unary_minus.zx -o build/m32_unary_minus.wasm

build/m34_str_var.wasm: build/zvux-wasm tests/m34_str_var.zx
	$(RUN) ./build/zvux-wasm tests/m34_str_var.zx -o build/m34_str_var.wasm

build/m34_shortcircuit_fn.wasm: build/zvux-wasm tests/m34_shortcircuit_fn.zx
	$(RUN) ./build/zvux-wasm tests/m34_shortcircuit_fn.zx -o build/m34_shortcircuit_fn.wasm

test-wasm: build/m13_wasm.wasm build/m14_wasm_data.wasm build/m15_wasm_fn.wasm build/m17_bounds.wasm build/m18_for.wasm build/m20_bitwise.wasm build/m24_struct.wasm build/m28_ptr_wasm.wasm build/m32_unary_minus.wasm build/m34_str_var.wasm build/m34_shortcircuit_fn.wasm
	bash tests/check_wasm.sh build/m13_wasm.wasm
	bash tests/check_wasm.sh build/m14_wasm_data.wasm
	bash tests/check_wasm.sh build/m15_wasm_fn.wasm
	bash tests/check_wasm.sh build/m17_bounds.wasm
	bash tests/check_wasm.sh build/m18_for.wasm
	bash tests/check_wasm.sh build/m20_bitwise.wasm
	bash tests/check_wasm.sh build/m24_struct.wasm
	bash tests/check_wasm.sh build/m28_ptr_wasm.wasm
	bash tests/check_wasm.sh build/m32_unary_minus.wasm
	bash tests/check_wasm.sh build/m34_str_var.wasm
	bash tests/check_wasm.sh build/m34_shortcircuit_fn.wasm

# M26: deterministic differential fuzz (stage0 vs self-host). Requires zvux2,
# which `make test` builds through the self-host fixed-point check.
fuzz: build/zvux2
	bash tests/fuzz.sh $(FUZZ_N) $(FUZZ_SEED)

FUZZ_N ?= 40
FUZZ_SEED ?= 20261130

bench: build/zvux0
	bash tests/bench.sh $(N)

bundle: build/m9_stdlib.bundled.zx

build/%.bundled.zx: tests/%.zx tools/zxbundle.sh
	mkdir -p build
	bash tools/zxbundle.sh $< -o $@

# Generated code begins at file offset 0xB0 and is mapped at 0x4000B0.
inspect: build/m1_arith
	readelf -h -l build/m1_arith
	readelf -d build/m1_arith
	dd if=build/m1_arith of=build/m1_code.bin bs=1 skip=176
	ndisasm -b64 -o0x4000b0 build/m1_code.bin || \
	objdump -D -b binary -m i386:x86-64 --adjust-vma=0x4000b0 build/m1_code.bin

build/m1_arith: build/zvux0 tests/m1_arith.zx
	$(RUN) ./build/zvux0 tests/m1_arith.zx -o build/m1_arith

inspect-m2: build/m2_fn
	readelf -h -l build/m2_fn
	readelf -d build/m2_fn
	dd if=build/m2_fn of=build/m2_code.bin bs=1 skip=176
	ndisasm -b64 -o0x4000b0 build/m2_code.bin || \
	objdump -D -b binary -m i386:x86-64 --adjust-vma=0x4000b0 build/m2_code.bin

build/m2_fn: build/zvux0 tests/m2_fn.zx
	$(RUN) ./build/zvux0 tests/m2_fn.zx -o build/m2_fn

inspect-m3: build/m3_struct
	readelf -h -l build/m3_struct
	readelf -d build/m3_struct
	dd if=build/m3_struct of=build/m3_code.bin bs=1 skip=176
	ndisasm -b64 -o0x4000b0 build/m3_code.bin || \
	objdump -D -b binary -m i386:x86-64 --adjust-vma=0x4000b0 build/m3_code.bin

build/m3_struct: build/zvux0 tests/m3_struct.zx
	$(RUN) ./build/zvux0 tests/m3_struct.zx -o build/m3_struct

inspect-m4: build/m4_result
	readelf -h -l build/m4_result
	readelf -d build/m4_result
	dd if=build/m4_result of=build/m4_code.bin bs=1 skip=176
	ndisasm -b64 -o0x4000b0 build/m4_code.bin || \
	objdump -D -b binary -m i386:x86-64 --adjust-vma=0x4000b0 build/m4_code.bin

build/m4_result: build/zvux0 tests/m4_result.zx
	$(RUN) ./build/zvux0 tests/m4_result.zx -o build/m4_result

inspect-m5: build/m5_fileio build/m5_pe.exe
	readelf -h -l build/m5_fileio
	readelf -d build/m5_fileio
	bash tests/check_pe.sh build/m5_pe.exe

build/m5_fileio: build/zvux0 tests/m5_fileio.zx
	$(RUN) ./build/zvux0 tests/m5_fileio.zx -o build/m5_fileio

build/m5_pe.exe: build/zvux0 tests/m5_pe.zx
	$(RUN) ./build/zvux0 tests/m5_pe.zx -o build/m5_pe.exe -t pe

# Milestone 6: the compiler written in Zvux builds itself.
build/zvux1: build/zvux0 bootstrap/compiler.zx
	$(RUN) ./build/zvux0 bootstrap/compiler.zx -o build/zvux1

build/zvux2: build/zvux1 bootstrap/compiler.zx
	$(RUN) ./build/zvux1 bootstrap/compiler.zx -o build/zvux2

build/zvux3: build/zvux2 bootstrap/compiler.zx
	$(RUN) ./build/zvux2 bootstrap/compiler.zx -o build/zvux3

inspect-m6: build/zvux3
	readelf -h -l build/zvux2
	readelf -d build/zvux2
	cmp -s build/zvux2 build/zvux3 && echo "self-host fixed point: zvux2 == zvux3"
	bash tests/check_pe.sh build/m5_pe.exe

# M35: focused self-host feature checks (the full suite also runs these via tests/run.sh).
test-selfhost: build/zvux2
	@set -e; \
	check() { \
	  t="$$1"; exp="$$2"; code="$$3"; \
	  $(RUN) ./build/zvux2 "tests/$$t.zx" -o "build/$$t.self.bin"; \
	  set +e; out="$$($(RUN) "./build/$$t.self.bin" 2>&1)"; rc=$$?; set -e; \
	  want="$$(printf '%b' "$$exp")"; \
	  if [ "$$out" != "$$want" ] || [ "$$rc" != "$$code" ]; then \
	    echo "FAIL $$t -> got=$$out rc=$$rc"; exit 1; \
	  fi; \
	  echo "PASS $$t (self-host)"; \
	}; \
	check m35_self_array '4\n10\n40\n99\n179' 0; \
	check m35_self_struct '10\n20\n33' 0; \
	check m35_self_ptr '41\n7\n8\n8\n0\n42\n9\n1' 0; \
	check m35_self_bounds '10\n30\nindex out of bounds' 3; \
	check m36_self_literals '16\n255\n42\n10\n255\n255' 0; \
	check m36_self_const '14\n5\n2\n21' 0; \
	check m36_self_slice '2\n20\n30\n99\n99' 0; \
	check m36_self_result '1\n0\n42\n0\n1\n7\n1' 0; \
	check m36_self_match '9\n5\n11\n7' 0; \
	check m34_str_var 'ab\nLONG\n79' 0

clean:
	rm -rf build

EXAMPLES := $(wildcard examples/*.zx)

examples: build/zvux0 $(EXAMPLES)
	mkdir -p build/examples
	@for f in $(EXAMPLES); do n=$$(basename $$f .zx); \
		$(RUN) ./build/zvux0 $$f -o build/examples/$$n && \
		chmod +x build/examples/$$n && \
		echo "--- $$n ---" && $(RUN) build/examples/$$n; \
	done
