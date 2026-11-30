#!/usr/bin/env bash
# M26/M29: deterministic differential fuzz — Stage-0 vs the self-hosted compiler.
#
# Pure Bash + coreutils. No Python, no libc, no external compiler. The two
# compilers must (a) never crash or hang, (b) agree on accept/reject,
# (c) emit the same line:col + message on rejection, and (d) produce identical
# stdout for every accepted program.
#
# Only the shared language subset is generated: arithmetic, comparisons,
# if/else, while, functions, bitwise/shifts, direct and assigned strings,
# unary ! and unary -, short-circuit &&/|| with side effects, and function calls.
# Transient sandbox failures (qemu file-open hiccups) are retried up to 3
# times before being reported, so a real regression must reproduce 3 times.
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

norm_diag() {
    sed 's/\x1b\[[0-9;]*m//g' "$1" \
        | sed -n 's/.*error at line \([0-9:]*\) \(.*\)$/\1 \2/p' | head -1
}

# One attempt for one generated program. Returns 0 when the two compilers
# agree, 1 otherwise. A negative return means "transient, retry".
attempt() {
    timeout 20 "${RUN[@]}" ./build/zvux0 "$WORK/case.zx" -o "$WORK/s0.bin" \
        >"$WORK/s0.all" 2>&1
    local rc0=$?
    A_RC0=$rc0
    timeout 20 "${RUN[@]}" ./build/zvux2 "$WORK/case.zx" -o "$WORK/s2.bin" \
        >"$WORK/s2.all" 2>&1
    local rc2=$?
    A_RC2=$rc2

    if [ "$rc0" -ge 124 ] || [ "$rc2" -ge 124 ]; then return 1; fi
    if [ "$rc0" -ge 128 ] || [ "$rc2" -ge 128 ]; then return 1; fi

    local ok0=0 ok2=0
    [ "$rc0" -eq 0 ] && ok0=1
    [ "$rc2" -eq 0 ] && ok2=1
    if [ "$ok0" -ne "$ok2" ]; then return 1; fi

    # A compiler error naming the input file is an environment hiccup here,
    # not a deterministic compiler decision.
    if grep -aq 'cannot open input file' "$WORK/s0.all" || \
       grep -aq 'cannot open input file' "$WORK/s2.all"; then
        return 2
    fi

    if [ "$ok0" -eq 0 ]; then
        local d0 d2
        d0="$(norm_diag "$WORK/s0.all")"
        d2="$(norm_diag "$WORK/s2.all")"
        if [ -z "$d0" ] || [ -z "$d2" ] || [ "$d0" != "$d2" ]; then
            LAST_REASON="diagnostics differ: stage0='$d0' selfhost='$d2'"
            return 1
        fi
        LAST_KIND=rejected
        return 0
    fi

    timeout 20 "${RUN[@]}" "$WORK/s0.bin" >"$WORK/r0.out" 2>/dev/null
    local rr0=$?
    timeout 20 "${RUN[@]}" "$WORK/s2.bin" >"$WORK/r2.out" 2>/dev/null
    local rr2=$?
    if [ "$rr0" -ge 124 ] || [ "$rr2" -ge 124 ] || \
       [ "$rr0" -ge 128 ] || [ "$rr2" -ge 128 ]; then return 2; fi
    if [ "$rr0" -ne "$rr2" ] || ! cmp -s "$WORK/r0.out" "$WORK/r2.out"; then
        LAST_REASON="generated programs differ: exit $rr0/$rr2"
        LAST_KIND=valid
        return 1
    fi
    LAST_KIND=accepted
    return 0
}

report_fail() {
    echo "FAIL case $1 (after 3 attempts): $LAST_REASON"
    echo "--- program ---"
    cat "$WORK/case.zx"
    echo "--- stage0 rc=$2 output ---"
    cat "$WORK/s0.all"
    echo "--- self-host rc=$3 output ---"
    cat "$WORK/s2.all"
    echo "--- run outputs ---"
    echo "stage0: $(cat "$WORK/r0.out" 2>/dev/null | tr '\n' '|')"
    echo "self:   $(cat "$WORK/r2.out" 2>/dev/null | tr '\n' '|')"
    fail=$((fail+1))
}

i=0
while [ "$i" -lt "$N" ]; do
    a=$((RANDOM % 300))
    b=$((RANDOM % 60))
    c=$((RANDOM % 12))
    case $((RANDOM % 15)) in
        0) expr="($a + $b) - $c" ;;
        1) expr="$a - ($b + $c)" ;;
        2) expr="$a * $b + $c" ;;
        3) expr="$a + $b * $c" ;;
        4) expr="$a - $b - $c" ;;
        5) expr="$a - f() + $c" ;;   # the M24 precedence regression shape
        6) expr="$a + ($b - $c)" ;;
        7) expr="$a - ($b - $c)" ;;
        8) expr="$a & $b | $c" ;;
        9) expr="($a << 3) + $c" ;;
        10) expr="$a && $b" ;;       # short-circuit and
        11) expr="$a || $b" ;;       # short-circuit or
        12) expr="!($a == $b)" ;;    # unary not
        13) expr="-$a" ;;            # unary minus on a literal
        14) expr="-($b + $c)" ;;     # unary minus on a grouped expression
    esac

    case $((RANDOM % 17)) in
        0) body="print(zzz)" ;;                  # unknown variable
        1) body="print($a +)" ;;                 # missing operand
        2) body="let q = @" ;;                   # unknown character
        3) body="print(\"hi\")" ;;                # direct string literal
        4) body="let w = 0; while (w < 3) { print(w); w = w + 1; }" ;;
        5) body="print(f($c))" ;;                 # function call without args
        6) body="print(g($c))" ;;                 # function call with args
        7) body="let s = \"ab\"; s = \"LONG\"; print(s)" ;;  # string reassignment
        8) body="print($a && h())" ;;         # RHS prints only when reached
        9) body="print($a || h())" ;;         # RHS skipped when LHS is true
        10) body="print(h() && ($a / ($b + 1)))" ;; # RHS is evaluated here
        11|12|13|14|15|16) body="print(x + y)
if (x > y) { print(1); } else { print(0); }
let z = x - y;
print(z)" ;;
    esac

    {
        echo "fn f() -> i64 { return $a; }"
        echo "fn g(v: i64) -> i64 { return v + $c; }"
        echo "fn h() -> i64 { print(99); return 1; }"
        echo "let x = $expr;"
        echo "let y = $c;"
        echo "$body"
        echo "exit(0)"
    } > "$WORK/case.zx"

    LAST_REASON="unknown"
    LAST_KIND=valid
    tryn=1
    while [ "$tryn" -le 3 ]; do
        attempt
        ar=$?
        [ "$ar" -eq 0 ] && break
        [ "$ar" -eq 2 ] && { tryn=$((tryn+1)); continue; }
        # Deterministic-looking failures still get one quiet retry so that a
        # single sandbox glitch cannot fail the suite; real bugs repeat.
        tryn=$((tryn+1))
    done

    if [ "$ar" -ne 0 ]; then
        report_fail "$i" "${A_RC0:-?}" "${A_RC2:-?}"
        i=$((i+1)); continue
    fi
    if [ "$LAST_KIND" = rejected ]; then rejected=$((rejected+1)); else accepted=$((accepted+1)); fi
    pass=$((pass+1))
    i=$((i+1))
done

echo "----"
echo "fuzz seed=$SEED cases=$N passed=$pass failed=$fail accepted=$accepted rejected=$rejected"
[ "$fail" -eq 0 ]
