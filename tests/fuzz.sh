#!/usr/bin/env bash
# M26: deterministic differential fuzz — Stage-0 vs the self-hosted compiler.
#
# Pure Bash + coreutils. No Python, no libc, no external compiler. The two
# compilers must (a) never crash or hang, (b) agree on accept/reject, and
# (c) produce identical stdout for every accepted program.
#
# usage: bash tests/fuzz.sh [CASES] [SEED]
set -uo pipefail
cd "$(dirname "$0")/.."

if [ "$(uname -m)" = "x86_64" ]; then
    RUN=()
else
    RUN=(qemu-x86_64-static)
fi

N="${1:-40}"
SEED="${2:-20261130}"
WORK="${TMPDIR:-/tmp}/zvux-fuzz-$$"
mkdir -p "$WORK"
trap 'rm -rf "$WORK"' EXIT

if [ ! -x build/zvux0 ] || [ ! -x build/zvux2 ]; then
    echo "fuzz: build the compiler chain first (make && self-host build/zvux2)" >&2
    exit 2
fi

RANDOM="$SEED"                      # reproducible on every run
pass=0
fail=0
accepted=0
rejected=0

report_fail() {
    echo "FAIL case $1: $2"
    echo "--- program ---"
    cat "$WORK/case.zx"
    echo "--- stage0 rc=$3 output ---"
    cat "$WORK/s0.all"
    echo "--- self-host rc=$4 output ---"
    cat "$WORK/s2.all"
    fail=$((fail+1))
}

i=0
while [ "$i" -lt "$N" ]; do
    a=$((RANDOM % 300))
    b=$((RANDOM % 60))
    c=$((RANDOM % 12))
    case $((RANDOM % 8)) in
        0) expr="($a + $b) - $c" ;;
        1) expr="$a - ($b + $c)" ;;
        2) expr="$a * $b + $c" ;;
        3) expr="$a + $b * $c" ;;
        4) expr="$a - $b - $c" ;;
        5) expr="$a - f() + $c" ;;   # the M24 precedence regression shape
        6) expr="$a + ($b - $c)" ;;
        7) expr="$a - ($b - $c)" ;;
    esac

    case $((RANDOM % 10)) in
        0) body="print(zzz);" ;;                 # unknown variable
        1) body="print($a +);" ;;                # missing operand
        2) body="let x = @;" ;;                  # unknown character
        3|4|5|6|7|8|9) body="print(x + y);
if (x > y) { print(1); } else { print(0); }
let z = x - y;
print(z);" ;;
    esac

    {
        echo "fn f() -> i64 { return $a; }"
        echo "let x = $expr;"
        echo "let y = $c;"
        echo "$body"
        echo "exit(0)"
    } > "$WORK/case.zx"

    timeout 20 "${RUN[@]}" ./build/zvux0 "$WORK/case.zx" -o "$WORK/s0.bin" \
        >"$WORK/s0.all" 2>&1
    rc0=$?
    timeout 20 "${RUN[@]}" ./build/zvux2 "$WORK/case.zx" -o "$WORK/s2.bin" \
        >"$WORK/s2.all" 2>&1
    rc2=$?

    # A hung compiler (124) or a signal (>=128) is always a failure.
    if [ "$rc0" -ge 124 ] || [ "$rc2" -ge 124 ]; then
        report_fail "$i" "compiler hung" "$rc0" "$rc2"
        i=$((i+1)); continue
    fi
    if [ "$rc0" -ge 128 ] || [ "$rc2" -ge 128 ]; then
        report_fail "$i" "compiler crashed" "$rc0" "$rc2"
        i=$((i+1)); continue
    fi

    ok0=0; [ "$rc0" -eq 0 ] && ok0=1
    ok2=0; [ "$rc2" -eq 0 ] && ok2=1
    if [ "$ok0" -ne "$ok2" ]; then
        report_fail "$i" "compilers disagree on accept/reject" "$rc0" "$rc2"
        i=$((i+1)); continue
    fi

    if [ "$ok0" -eq 0 ]; then
        rejected=$((rejected+1))
        # Unified diagnostics: same line:col AND same message from both compilers.
        norm() { sed 's/\x1b\[[0-9;]*m//g' "$1" \
            | sed -n 's/.*error at line \([0-9:]*\) \(.*\)$/\1 \2/p' | head -1; }
        d0="$(norm "$WORK/s0.all")"
        d2="$(norm "$WORK/s2.all")"
        if [ -z "$d0" ] || [ -z "$d2" ] || [ "$d0" != "$d2" ]; then
            report_fail "$i" "diagnostics differ: stage0='$d0' selfhost='$d2'" "$rc0" "$rc2"
            i=$((i+1)); continue
        fi
    else
        accepted=$((accepted+1))
        timeout 20 "${RUN[@]}" "$WORK/s0.bin" >"$WORK/r0.out" 2>/dev/null
        rr0=$?
        timeout 20 "${RUN[@]}" "$WORK/s2.bin" >"$WORK/r2.out" 2>/dev/null
        rr2=$?
        if [ "$rr0" -ne "$rr2" ] || ! cmp -s "$WORK/r0.out" "$WORK/r2.out"; then
            report_fail "$i" "generated programs differ" "$rc0" "$rc2"
            i=$((i+1)); continue
        fi
    fi

    pass=$((pass+1))
    i=$((i+1))
done

echo "----"
echo "fuzz seed=$SEED cases=$N passed=$pass failed=$fail accepted=$accepted rejected=$rejected"
[ "$fail" -eq 0 ]
