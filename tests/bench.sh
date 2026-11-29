#!/usr/bin/env bash
# ZVUX M8: reproducible timing harness for generated ELF64 programs.
set -uo pipefail
cd "$(dirname "$0")/.."

if [ "$(uname -m)" = "x86_64" ]; then
    RUN=()
else
    RUN=(qemu-x86_64-static)
fi

N="${1:-3}"
mkdir -p build
nasm -fbin bootstrap/stage0.asm -o build/zvux0
chmod +x build/zvux0

echo "Zvux benchmark (runs per case: $N)"
if [ "${#RUN[@]}" -ne 0 ]; then
    echo "NOTE: host is not x86-64; numbers include qemu-user overhead."
else
    echo "NOTE: native x86-64 host; numbers are representative."
fi
echo

fail=0
for name in bench_fib bench_loop bench_array; do
    if ! timeout 60 "${RUN[@]}" ./build/zvux0 "tests/${name}.zx" -o "build/${name}.bin" >/dev/null 2>&1; then
        echo "FAIL compile: $name"
        fail=1
        continue
    fi

    total_ns=0
    ok=1
    for _ in $(seq 1 "$N"); do
        start_ns=$(date +%s%N)
        timeout 120 "${RUN[@]}" "./build/${name}.bin" >/dev/null 2>&1 || ok=0
        end_ns=$(date +%s%N)
        total_ns=$((total_ns + end_ns - start_ns))
    done

    if [ "$ok" -ne 1 ]; then
        echo "FAIL run: $name"
        fail=1
        continue
    fi

    avg_ns=$((total_ns / N))
    avg_ms=$((avg_ns / 1000000))
    printf '%-14s avg %8d.%03d ms  (%d runs)\n' "$name" "$((avg_ms / 1000))" "$((avg_ms % 1000))" "$N"
done

echo
echo "Run 'make bench N=5' on your Kali laptop for stable numbers."
exit "$fail"
