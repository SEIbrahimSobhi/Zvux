# ZVUX Milestone 2 build file (M1 regressions included)
# On x86-64 Kali: everything runs natively.
# On other hosts (e.g. this ARM64 sandbox): qemu-user-static is used for tests.

ARCH := $(shell uname -m)
ifeq ($(ARCH),x86_64)
RUN :=
else
RUN := qemu-x86_64-static
endif

.PHONY: all test inspect inspect-m2 clean

all: build/zvux0

build/zvux0: bootstrap/stage0.asm
	mkdir -p build
	nasm -fbin bootstrap/stage0.asm -o build/zvux0
	chmod +x build/zvux0

test: build/zvux0
	bash tests/run.sh

inspect: build/m1_arith
	readelf -h -l build/m1_arith
	readelf -d build/m1_arith
	dd if=build/m1_arith of=build/m1_code.bin bs=1 skip=120
	ndisasm -b64 -o0x400078 build/m1_code.bin || \
	objdump -D -b binary -m i386:x86-64 --adjust-vma=0x400078 build/m1_code.bin

build/m1_arith: build/zvux0 tests/m1_arith.zx
	$(RUN) ./build/zvux0 tests/m1_arith.zx -o build/m1_arith

inspect-m2: build/m2_fn
	readelf -h -l build/m2_fn
	readelf -d build/m2_fn
	dd if=build/m2_fn of=build/m2_code.bin bs=1 skip=120
	ndisasm -b64 -o0x400078 build/m2_code.bin || \
	objdump -D -b binary -m i386:x86-64 --adjust-vma=0x400078 build/m2_code.bin

build/m2_fn: build/zvux0 tests/m2_fn.zx
	$(RUN) ./build/zvux0 tests/m2_fn.zx -o build/m2_fn

clean:
	rm -rf build
