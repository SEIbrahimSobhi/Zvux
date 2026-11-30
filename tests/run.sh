#!/usr/bin/env bash
# ZVUX acceptance tests (M1-M21: x86-64, PE, self-host, AArch64, WASM).
set -uo pipefail

cd "$(dirname "$0")/.."

if [ "$(uname -m)" = "x86_64" ]; then
    RUN=()
else
    RUN=(qemu-x86_64-static)
fi

mkdir -p build
nasm -fbin bootstrap/stage0.asm -o build/zvux0
chmod +x build/zvux0

pass=0
fail=0

expect_ok() {
    local name="$1" expected_out="$2" expected_code="$3"
    local out_file="build/${name}.out" bin="build/${name}.bin"

    if ! timeout 60 "${RUN[@]}" ./build/zvux0 "tests/${name}.zx" -o "$bin" >/dev/null 2>&1; then
        echo "FAIL compile: $name"
        fail=$((fail+1))
        return
    fi

    timeout 10 "${RUN[@]}" "./$bin" >"$out_file" 2>&1
    local code=$?
    local actual
    actual="$(printf '%s' "$(cat "$out_file")")"

    if [ "$actual" = "$expected_out" ] && [ "$code" = "$expected_code" ]; then
        echo "PASS $name -> output=$(printf %q "$actual") exit=$code"
        pass=$((pass+1))
    else
        echo "FAIL $name -> expected=$(printf %q "$expected_out")/$expected_code got=$(printf %q "$actual")/$code"
        fail=$((fail+1))
    fi
}

expect_ok_bundled() {
    local name="$1" expected_out="$2" expected_code="$3"
    local src="build/${name}.bundled.zx" out_file="build/${name}.out" bin="build/${name}.bin"

    if ! bash tools/zxbundle.sh "tests/${name}.zx" -o "$src" >/dev/null 2>&1; then
        echo "FAIL bundle: $name"
        fail=$((fail+1))
        return
    fi
    if ! timeout 60 "${RUN[@]}" ./build/zvux0 "$src" -o "$bin" >/dev/null 2>&1; then
        echo "FAIL compile bundled: $name"
        fail=$((fail+1))
        return
    fi

    timeout 10 "${RUN[@]}" "./$bin" >"$out_file" 2>&1
    local code=$?
    local actual
    actual="$(printf '%s' "$(cat "$out_file")")"

    if [ "$actual" = "$expected_out" ] && [ "$code" = "$expected_code" ]; then
        echo "PASS $name (bundled) -> output=$(printf %q "$actual") exit=$code"
        pass=$((pass+1))
    else
        echo "FAIL $name (bundled) -> expected=$(printf %q "$expected_out")/$expected_code got=$(printf %q "$actual")/$code"
        fail=$((fail+1))
    fi
}

expect_error() {
    local name="$1" needle="$2" target="${3:-elf}"
    local err_file="build/${name}.err"

    if [ "$target" = "pe" ]; then
        timeout 60 "${RUN[@]}" ./build/zvux0 "tests/${name}.zx" -o "build/${name}.exe" -t pe >"$err_file" 2>&1
    else
        timeout 60 "${RUN[@]}" ./build/zvux0 "tests/${name}.zx" -o "build/${name}.bin" >"$err_file" 2>&1
    fi
    local code=$?
    if [ "$code" -ne 0 ] && grep -Fq "$needle" "$err_file"; then
        echo "PASS $name -> diagnostic $(printf %q "$needle")"
        pass=$((pass+1))
    else
        echo "FAIL $name -> expected error containing $needle (code=$code)"
        cat "$err_file"
        fail=$((fail+1))
    fi
}

expect_ok m1_arith      '17'      0
expect_ok m1_ops        $'1\n-5'  2
expect_ok m1_precedence $'13\n20\n11' 0
expect_ok m1_negative   $'-42\n-1' 0
expect_ok m32_unary_minus $'-42\n-5\n5\n3\n-5\n-6\n7' 0
expect_ok m34_str_var $'ab\nLONG\n79' 0
expect_ok m34_shortcircuit_fn $'0\n1\n99\n1\n99\n1\n0\n0' 0
expect_ok m1_div        $'14\n2'  0
expect_error m1_error_unknown 'unknown variable'

expect_ok m2_cmp   $'1\n0\n1\n1\n1\n0\n1\n0\n0\n1' 0
expect_ok m2_if    $'1\n4' 0
expect_ok m2_loops $'0\n1\n2\n0\n1\n2' 0
expect_ok m2_fn    $'15\n21' 0
expect_ok m2_rec   $'120\n48' 0

expect_ok m3_str    $'hello\na\nb\n4\nxyz\n3\n121' 0
expect_ok m3_array  $'10\n20\n30\n3\n99\n2\n10\n99\n77' 0
expect_ok m3_ptr    $'41\n7' 0
expect_ok m3_struct $'10\n20\n33' 0

expect_ok m4_const  $'14\n5\n111' 0
expect_ok m4_null   $'1\n1' 0
expect_ok m4_arena  $'42\n7' 0
expect_ok m4_result $'1\n0\n42\n1\n7\n9' 0
expect_error m4_error_const_div     'division by zero in const expression'
expect_error m4_error_result        'expected Result[T, E] type annotation'
expect_error m4_error_result_value  'expected a Result value'

expect_ok m5_syscalls  $'1\n1\n1' 0
expect_ok m5_fileio    $'1\n2\n0\n2\n19279\n0' 0

expect_pe() {
    local name="$1"
    local exe="build/${name}.exe"
    local rev="build/${name}_rev.exe"
    if ! timeout 60 "${RUN[@]}" ./build/zvux0 "tests/${name}.zx" -o "$exe" -t pe >"build/${name}.pe.compile" 2>&1; then
        echo "FAIL PE compile: $name"
        cat "build/${name}.pe.compile"
        fail=$((fail+1))
        return
    fi
    if ! timeout 60 "${RUN[@]}" ./build/zvux0 "tests/${name}.zx" -t pe -o "$rev" >"build/${name}.pe.compile.rev" 2>&1; then
        echo "FAIL PE compile (reversed flags): $name"
        cat "build/${name}.pe.compile.rev"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_pe.sh "$exe" >"build/${name}.pe.out" 2>&1 \
       && bash tests/check_pe.sh "$rev" >"build/${name}.pe.rev.out" 2>&1; then
        echo "PASS $name -> PE32+ headers, imports, Win64 calls and -t/-o order verified"
        pass=$((pass+1))
    else
        echo "FAIL PE structure: $name"
        cat "build/${name}.pe.out" "build/${name}.pe.rev.out"
        fail=$((fail+1))
    fi
}

expect_pe m5_pe

expect_ok_bundled m9_stdlib $'9\n3\n7\n10\n6\n1024\n1\n0\n5\n1\n0\n-1\n1\n121\nfrom stdlib' 0
expect_ok_bundled m9_stdlib_array $'22\n9\n2\n1\n0\n4\n7\n4\n4\n5\n5' 0
expect_ok_bundled m9_stdlib_bits $'1\n9\n11\n11\n1\n0\n5\n1\n1\n1\n65\n97' 0
expect_ok_bundled m9_stdlib_format_rand $'1\n1\n4\n1\n4\n1\n12345\n-42\n12\n2\n1\n1189442682\n1697253807\n1\n1' 0
expect_ok_bundled m9_stdlib_search_sort $'6\n-1\n0\n4\n1\n2\n5\n9\n2\n-1' 0
expect_ok m9_bitwise $'8\n14\n6\n-1\n16\n15\n-4\n1\n2' 0
expect_ok m10_unary $'1\n-5\n1\n2' 0
expect_ok m10_unicode $'41\n0' 0
expect_ok m10_no_semi $'10\n1' 0
expect_pe m7_bounds_array
expect_error m5_error_pe_syscall 'syscall stdlib is Linux-only' pe

expect_ok m6_nested   $'40' 0
expect_ok m6_builtins $'65\n123456\n987654321\n1\n1' 0

expect_ok m7_shortcircuit $'0\n1\n99\n1\n99\n1\n0\n1' 0
expect_ok m7_match $'9\n5\n11\n7' 0
expect_error m7_error_match 'match requires a Result value'
expect_ok m7_bounds_array    $'10\n30\nindex out of bounds' 3
expect_ok m7_bounds_negative 'index out of bounds' 3
expect_ok m7_bounds_slice    $'2\n20\nindex out of bounds' 3
expect_ok m7_bounds_store    'index out of bounds' 3
expect_ok m7_bounds_assign   '3' 0
expect_ok m7_literals $'16\n255\n42\n10\n255\n255' 0
expect_error m7_error_hex 'invalid digit in numeric literal'
expect_error m7_error_bin 'invalid digit in numeric literal'
expect_ok m7_manyfunc $'0\n59' 0
expect_ok m7_manylocals $'0\n39' 0
expect_error m7_error_locals 'too many variables (limit: 64)'
expect_error m7_error_funcs 'too many functions (limit: 112)'

expect_ok m36_self_literals $'16\n255\n42\n10\n255\n255' 0
expect_ok m36_self_const    $'14\n5\n2\n21' 0
expect_ok m36_self_slice    $'2\n20\n30\n99\n99' 0
expect_ok m36_self_result   $'1\n0\n42\n0\n1\n7\n1' 0
expect_ok m36_self_match    $'9\n5\n11\n7' 0

expect_selfhost() {
    local log="build/m6_selfhost.log"
    local out="build/m6_smoke.out"
    : >"$log"
    if ! timeout 60 "${RUN[@]}" ./build/zvux0 bootstrap/compiler.zx -o build/zvux1 >>"$log" 2>&1; then
        echo "FAIL self-host: stage0 -> zvux1"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if ! timeout 60 "${RUN[@]}" ./build/zvux1 bootstrap/compiler.zx -o build/zvux2 >>"$log" 2>&1; then
        echo "FAIL self-host: zvux1 -> zvux2"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if ! timeout 60 "${RUN[@]}" ./build/zvux2 bootstrap/compiler.zx -o build/zvux3 >>"$log" 2>&1; then
        echo "FAIL self-host: zvux2 -> zvux3"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if ! cmp -s build/zvux2 build/zvux3; then
        echo "FAIL self-host: zvux2 and zvux3 differ (no fixed point)"
        fail=$((fail+1))
        return
    fi
    if ! timeout 60 "${RUN[@]}" ./build/zvux2 tests/m6_smoke.zx -o build/m6_smoke.bin >>"$log" 2>&1; then
        echo "FAIL self-host: zvux2 cannot compile smoke test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    timeout 10 "${RUN[@]}" ./build/m6_smoke.bin >"$out" 2>&1
    local code=$?
    local actual
    actual="$(printf '%s' "$(cat "$out")")"
    if [ "$actual" = "123" ] && [ "$code" = "7" ]; then
        echo "PASS self-host -> fixed point zvux2 == zvux3; smoke output=$(printf %q "$actual") exit=$code"
        pass=$((pass+1))
    else
        echo "FAIL self-host smoke -> expected=123/7 got=$(printf %q "$actual")/$code"
        fail=$((fail+1))
    fi
}

expect_selfhost

expect_selfhost_bitwise() {
    local name="m9_bitwise" expected=$'8\n14\n6\n-1\n16\n15\n-4\n1\n2'
    local log="build/${name}.self.log" out="build/${name}.self.out" bin="build/${name}.self.bin"
    if ! timeout 60 "${RUN[@]}" ./build/zvux2 "tests/${name}.zx" -o "$bin" >"$log" 2>&1; then
        echo "FAIL self-host bitwise compile: $name"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    timeout 10 "${RUN[@]}" "./$bin" >"$out" 2>&1
    local code=$?
    local actual
    actual="$(printf '%s' "$(cat "$out")")"
    if [ "$actual" = "$expected" ] && [ "$code" -eq 0 ]; then
        echo "PASS $name (self-hosted compiler) -> output=$(printf %q "$actual") exit=$code"
        pass=$((pass+1))
    else
        echo "FAIL $name (self-hosted compiler) -> expected=$(printf %q "$expected")/0 got=$(printf %q "$actual")/$code"
        fail=$((fail+1))
    fi
}

expect_selfhost_bitwise

expect_ok_selfhost() {
    local name="$1" expected="$2" expected_code="$3"
    local log="build/${name}.self.log" out="build/${name}.self.out" bin="build/${name}.self.bin"
    if ! timeout 60 "${RUN[@]}" ./build/zvux2 "tests/${name}.zx" -o "$bin" >"$log" 2>&1; then
        echo "FAIL self-host compile: $name"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    timeout 10 "${RUN[@]}" "./$bin" >"$out" 2>&1
    local code=$?
    local actual
    actual="$(printf '%s' "$(cat "$out")")"
    if [ "$actual" = "$expected" ] && [ "$code" = "$expected_code" ]; then
        echo "PASS $name (self-hosted compiler) -> output=$(printf %q "$actual") exit=$code"
        pass=$((pass+1))
    else
        echo "FAIL $name (self-hosted compiler) -> expected=$(printf %q "$expected")/$expected_code got=$(printf %q "$actual")/$code"
        fail=$((fail+1))
    fi
}

expect_ok_selfhost m10_unary_self $'1\n-5\n1\n2' 0
expect_ok_selfhost m10_unicode_self $'41\n0' 0
expect_ok_selfhost m10_no_semi $'10\n1' 0
expect_ok_selfhost m7_shortcircuit $'0\n1\n99\n1\n99\n1\n0\n1' 0
expect_ok m27_string_var $'abc\nXY\nLONGER\nLONGER' 0
expect_ok_selfhost m27_string_var $'abc\nXY\nLONGER\nLONGER' 0
expect_ok_selfhost m32_unary_minus $'-42\n-5\n5\n3\n-5\n-6\n7' 0
expect_ok_selfhost m34_str_var $'ab\nLONG\n79' 0
expect_ok_selfhost m34_self_for $'6' 0
expect_ok_selfhost m34_shortcircuit_fn $'0\n1\n99\n1\n99\n1\n0\n0' 0
expect_ok_selfhost m35_self_array $'4\n10\n40\n99\n179' 0
expect_ok_selfhost m35_self_struct $'10\n20\n33' 0
expect_ok_selfhost m35_self_ptr $'41\n7\n8\n8\n0\n42\n9\n1' 0
expect_ok_selfhost m35_self_bounds $'10\n30\nindex out of bounds' 3
expect_ok_selfhost m36_self_literals $'16\n255\n42\n10\n255\n255' 0
expect_ok_selfhost m36_self_const    $'14\n5\n2\n21' 0
expect_ok_selfhost m36_self_slice    $'2\n20\n30\n99\n99' 0
expect_ok_selfhost m36_self_result   $'1\n0\n42\n0\n1\n7\n1' 0
expect_ok_selfhost m36_self_match    $'9\n5\n11\n7' 0

expect_aarch64() {
    local name="$1" expected="$2"
    if ! command -v qemu-aarch64-static >/dev/null 2>&1; then
        echo "SKIP aarch64 (qemu-aarch64-static not installed)"
        return
    fi
    local log="build/${name}.log" out="build/${name}.out" bin="build/${name}.a64"
    if ! timeout 60 "${RUN[@]}" ./build/zvux0 bootstrap/arm64.zx -o build/zvux-arm64 >"$log" 2>&1; then
        echo "FAIL aarch64: cannot build zvux-arm64"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if ! timeout 60 "${RUN[@]}" ./build/zvux-arm64 "tests/${name}.zx" -o "$bin" >>"$log" 2>&1; then
        echo "FAIL aarch64: cannot compile $name"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if ! readelf -d "$bin" 2>&1 | grep -q 'There is no dynamic section'; then
        echo "FAIL aarch64: unexpected dynamic section in $name"
        fail=$((fail+1))
        return
    fi
    timeout 30 qemu-aarch64-static "$bin" >"$out" 2>&1
    local code=$?
    local actual
    actual="$(printf '%s' "$(cat "$out")")"
    if [ "$actual" = "$expected" ] && [ "$code" -eq 0 ]; then
        echo "PASS $name (AArch64 ELF, qemu) -> $(printf %q "$actual") exit=$code"
        pass=$((pass+1))
    else
        echo "FAIL $name -> expected=$(printf %q "$expected")/0 got=$(printf %q "$actual")/$code"
        fail=$((fail+1))
    fi
}

expect_aarch64 m11_arm64 $'42\n245\n5\n0\n-28\n1\n0\n1\n1\n2\n0\n1\n2\n21\n5\n5\n10\n8'
expect_aarch64 m12_arm64_data $'sum=\n60\nlen=\n3\n40\nsci: مرحبا'
expect_aarch64 m16_arm64_fn $'42\n120\n10'
expect_aarch64 m17_bounds $'20\n99'
expect_aarch64 m18_for $'10\n60'
expect_aarch64 m20_bitwise $'8\n14\n6\n32\n16\n9'
expect_ok m21_x86_64bit $'1099511627776\n1099511627781\n34359738368\n-1099511627776\n1048576\n2\n-5\n15' 0
expect_ok m24_struct $'10\n20\n33\n20\n53\n33\n22\n56' 0
expect_aarch64 m24_struct $'10\n20\n33\n20\n53\n33\n22\n56'
expect_aarch64 m28_ptr_arm $'41\n7\n1'
expect_ok m33_alloc $'42\n7' 0
expect_aarch64 m33_alloc $'42\n7'
expect_aarch64 m34_str_var $'ab\nLONG\n79'
expect_aarch64 m34_shortcircuit_fn $'0\n1\n99\n1\n99\n1\n0\n0'

expect_wasm() {
    local log="build/m13_wasm.log" bin="build/m13_wasm.wasm"
    if ! timeout 60 "${RUN[@]}" ./build/zvux0 bootstrap/wasm.zx -o build/zvux-wasm >"$log" 2>&1; then
        echo "FAIL wasm: cannot build zvux-wasm"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if ! timeout 60 "${RUN[@]}" ./build/zvux-wasm tests/m13_wasm.zx -o "$bin" >>"$log" 2>&1; then
        echo "FAIL wasm: cannot compile test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_wasm.sh "$bin" >>"$log" 2>&1; then
        echo "PASS m13_wasm (wasm32 + WASI imports, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m13_wasm: bad module structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin2="build/m14_wasm_data.wasm"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-wasm tests/m14_wasm_data.zx -o "$bin2" >>"$log" 2>&1; then
        echo "FAIL m14_wasm_data: cannot compile test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_wasm.sh "$bin2" >>"$log" 2>&1; then
        echo "PASS m14_wasm_data (strings + arrays + data section, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m14_wasm_data: bad module structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin3="build/m15_wasm_fn.wasm"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-wasm tests/m15_wasm_fn.zx -o "$bin3" >>"$log" 2>&1; then
        echo "FAIL m15_wasm_fn: cannot compile test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_wasm.sh "$bin3" >>"$log" 2>&1; then
        echo "PASS m15_wasm_fn (params + return + recursion, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m15_wasm_fn: bad module structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin4="build/m17_bounds.wasm"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-wasm tests/m17_bounds.zx -o "$bin4" >>"$log" 2>&1; then
        echo "FAIL m17_bounds: cannot compile test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_wasm.sh "$bin4" >>"$log" 2>&1; then
        echo "PASS m17_bounds (runtime bounds checks, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m17_bounds: bad module structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin5="build/m18_for.wasm"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-wasm tests/m18_for.zx -o "$bin5" >>"$log" 2>&1; then
        echo "FAIL m18_for: cannot compile test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_wasm.sh "$bin5" >>"$log" 2>&1; then
        echo "PASS m18_for (for loops, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m18_for: bad module structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin6="build/m20_bitwise.wasm"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-wasm tests/m20_bitwise.zx -o "$bin6" >>"$log" 2>&1; then
        echo "FAIL m20_bitwise: cannot compile test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_wasm.sh "$bin6" >>"$log" 2>&1; then
        echo "PASS m20_bitwise (bitwise + shifts, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m20_bitwise: bad module structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin7="build/m24_struct.wasm"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-wasm tests/m24_struct.zx -o "$bin7" >>"$log" 2>&1; then
        echo "FAIL m24_struct: cannot compile test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_wasm.sh "$bin7" >>"$log" 2>&1; then
        echo "PASS m24_struct (i64 struct fields, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m24_struct: bad module structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin8="build/m28_ptr_wasm.wasm"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-wasm tests/m28_ptr_wasm.zx -o "$bin8" >>"$log" 2>&1; then
        echo "FAIL m28_ptr_wasm: cannot compile test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_wasm.sh "$bin8" >>"$log" 2>&1; then
        echo "PASS m28_ptr_wasm (pointers + arena, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m28_ptr_wasm: bad module structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin9="build/m34_str_var.wasm"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-wasm tests/m34_str_var.zx -o "$bin9" >>"$log" 2>&1; then
        echo "FAIL m34_str_var: cannot compile test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_wasm.sh "$bin9" >>"$log" 2>&1; then
        echo "PASS m34_str_var (string variables + indexing, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m34_str_var: bad module structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin10="build/m34_shortcircuit_fn.wasm"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-wasm tests/m34_shortcircuit_fn.zx -o "$bin10" >>"$log" 2>&1; then
        echo "FAIL m34_shortcircuit_fn: cannot compile test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_wasm.sh "$bin10" >>"$log" 2>&1; then
        echo "PASS m34_shortcircuit_fn (&&/|| with calls, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m34_shortcircuit_fn: bad module structure"
        cat "$log"
        fail=$((fail+1))
    fi
}

expect_wasm

check_macho() {
    local log="build/m19_macho.log" bin="build/m19_macho.macho"
    if ! timeout 60 "${RUN[@]}" ./build/zvux0 bootstrap/macho.zx -o build/zvux-macho >"$log" 2>&1; then
        echo "FAIL macho: cannot build zvux-macho"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if ! timeout 60 "${RUN[@]}" ./build/zvux-macho tests/m19_macho.zx -o "$bin" >>"$log" 2>&1; then
        echo "FAIL m19_macho: cannot compile test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_macho.sh "$bin" >>"$log" 2>&1; then
        echo "PASS m19_macho (Mach-O 64 ARM64, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m19_macho: bad Mach-O structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin2="build/m24_struct.macho"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-macho tests/m24_struct.zx -o "$bin2" >>"$log" 2>&1; then
        echo "FAIL m24_struct: cannot compile Mach-O test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_macho.sh "$bin2" >>"$log" 2>&1; then
        echo "PASS m24_struct (Mach-O 64 ARM64, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m24_struct: bad Mach-O structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin3="build/m28_ptr_arm.macho"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-macho tests/m28_ptr_arm.zx -o "$bin3" >>"$log" 2>&1; then
        echo "FAIL m28_ptr_arm: cannot compile Mach-O test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_macho.sh "$bin3" >>"$log" 2>&1; then
        echo "PASS m28_ptr_arm (Mach-O 64 ARM64, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m28_ptr_arm: bad Mach-O structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin4="build/m33_alloc.macho"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-macho tests/m33_alloc.zx -o "$bin4" >>"$log" 2>&1; then
        echo "FAIL m33_alloc: cannot compile Mach-O test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_macho.sh "$bin4" >>"$log" 2>&1; then
        echo "PASS m33_alloc (Mach-O 64 ARM64, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m33_alloc: bad Mach-O structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin5="build/m34_str_var.macho"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-macho tests/m34_str_var.zx -o "$bin5" >>"$log" 2>&1; then
        echo "FAIL m34_str_var: cannot compile Mach-O test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_macho.sh "$bin5" >>"$log" 2>&1; then
        echo "PASS m34_str_var (Mach-O 64 ARM64, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m34_str_var: bad Mach-O structure"
        cat "$log"
        fail=$((fail+1))
    fi

    local bin6="build/m34_shortcircuit_fn.macho"
    if ! timeout 60 "${RUN[@]}" ./build/zvux-macho tests/m34_shortcircuit_fn.zx -o "$bin6" >>"$log" 2>&1; then
        echo "FAIL m34_shortcircuit_fn: cannot compile Mach-O test"
        cat "$log"
        fail=$((fail+1))
        return
    fi
    if bash tests/check_macho.sh "$bin6" >>"$log" 2>&1; then
        echo "PASS m34_shortcircuit_fn (Mach-O 64 ARM64, structural check)"
        pass=$((pass+1))
    else
        echo "FAIL m34_shortcircuit_fn: bad Mach-O structure"
        cat "$log"
        fail=$((fail+1))
    fi
}

check_macho

check_diagnostics() {
    local log="build/m27_diag.log"
    local i
    for i in arm64 wasm macho; do
        if ! timeout 60 "${RUN[@]}" ./build/zvux0 "bootstrap/${i}.zx" -o "build/zvux-${i}" >"$log" 2>&1; then
            echo "FAIL diagnostics: cannot build zvux-${i}"
            cat "$log"
            fail=$((fail+1))
            return
        fi
    done
    local name compiler
    for name in stage0 selfhost arm64 wasm macho; do
        case "$name" in
            stage0)   compiler=./build/zvux0 ;;
            selfhost) compiler=./build/zvux2 ;;
            *)        compiler="./build/zvux-${name}" ;;
        esac
        timeout 60 "${RUN[@]}" "$compiler" tests/m27_diag.zx -o "build/m27_diag_${name}.bin" >"$log" 2>&1
        local rc=$?
        if [ "$rc" -ne 0 ] && grep -Fq 'error at line 4:7 unknown variable' "$log"; then
            echo "PASS $name diagnostics -> error at line 4:7 unknown variable"
            pass=$((pass+1))
        else
            echo "FAIL $name diagnostics -> expected 'error at line 4:7 unknown variable' (rc=$rc)"
            cat "$log"
            fail=$((fail+1))
        fi
    done
}

check_diagnostics

echo "----"
echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
