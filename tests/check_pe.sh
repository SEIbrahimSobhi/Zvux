#!/usr/bin/env bash
# M5 test-only PE32+ validator, rewritten in pure Bash (no Python, no deps
# beyond xxd which Zvux already uses). No runtime dependency for programs.
set -uo pipefail

FILE="${1:-}"
if [ -z "$FILE" ] || [ ! -f "$FILE" ]; then
    echo "usage: $0 FILE.exe" >&2
    exit 2
fi

fail() { echo "PE check failed: $1" >&2; exit 1; }

hex() { xxd -p -s "$1" -l "$2" "$FILE" | tr -d '\n'; }
le() {
    local h="$1" r="" i
    for ((i=${#h}-2; i>=0; i-=2)); do r+="${h:i:2}"; done
    printf '%d' "$((16#$r))"
}
u16() { le "$(hex "$1" 2)"; }
u32() { le "$(hex "$1" 4)"; }
u64() { le "$(hex "$1" 8)"; }
eq() { [ "$1" = "$2" ] || fail "$3"; }
name_hex() { printf '%s' "$1" | xxd -p | tr -d '\n'; }
size=$(stat -c %s "$FILE")

eq "$(hex 0 2)" "4d5a" "DOS signature"
pe=$(u32 60)
eq "$(hex "$pe" 4)" "50450000" "PE signature"
eq "$(u16 $((pe+4)))" "$((0x8664))" "x86-64 machine"
eq "$(u16 $((pe+6)))" "2" "two sections"
eq "$(u16 $((pe+20)))" "$((0xF0))" "PE32+ optional header size"
opt=$((pe+24))
eq "$(u16 "$opt")" "$((0x20B))" "PE32+ magic"
eq "$(u32 $((opt+16)))" "$((0x1000))" "entry RVA"
eq "$(u64 $((opt+24)))" "$((0x400000))" "image base"
eq "$(u32 $((opt+32)))" "$((0x1000))" "section alignment"
eq "$(u32 $((opt+36)))" "$((0x200))" "file alignment"
eq "$(u32 $((opt+0x78)))" "$((0x2080))" "import directory RVA"
eq "$(u32 $((opt+0x7C)))" "40" "import directory size"
eq "$(u16 $((opt+0x46)))" "$((0x8120))" "no DYNAMIC_BASE"

s0=$((opt+0xF0))
s1=$((s0+40))
eq "$(hex "$s0" 8)" "2e74657874000000" ".text name"
eq "$(hex "$s1" 8)" "2e72646174610000" ".rdata name"
eq "$(u32 $((s0+12)))" "$((0x1000))" ".text RVA"
eq "$(u32 $((s0+20)))" "$((0x200))" ".text file offset"
eq "$(u32 $((s1+12)))" "$((0x2000))" ".rdata RVA"
eq "$(u32 $((s1+20)))" "$((0x600))" ".rdata file offset"
eq "$(u32 $((s0+36)))" "$((0x60000020))" ".text flags"
eq "$(u32 $((s1+36)))" "$((0x40000040))" ".rdata flags"

data=$((0x600))
eq "$(u64 "$data")" "$((0x2040))" "GetStdHandle IAT hint"
eq "$(u64 $((data+8)))" "$((0x2050))" "WriteFile IAT hint"
eq "$(u64 $((data+16)))" "$((0x205C))" "ExitProcess IAT hint"
eq "$(u64 $((data+32)))" "$((0x2040))" "IAT lookup 0"
eq "$(u64 $((data+48)))" "$((0x205C))" "IAT lookup 2"
eq "$(hex $((data+66)) 12)" "$(name_hex GetStdHandle)" "GetStdHandle name"
eq "$(hex $((data+82)) 9)" "$(name_hex WriteFile)" "WriteFile name"
eq "$(hex $((data+94)) 11)" "$(name_hex ExitProcess)" "ExitProcess name"
eq "$(hex $((data+192)) 12)" "$(name_hex KERNEL32.DLL)" "DLL name"
eq "$(u32 $((data+128)))" "$((0x2020))" "import lookup table"
eq "$(u32 $((data+144)))" "$((0x20C0))" "import name table"
eq "$(u32 $((data+148)))" "$((0x2000))" "IAT RVA"

code=$(hex $((0x200)) "$(u32 $((s0+8)))")
case "$code" in
    *ff142500204000*) : ;;
    *) fail "GetStdHandle IAT call" ;;
esac
case "$code" in
    *ff142508204000*) : ;;
    *) fail "WriteFile IAT call" ;;
esac
case "$code" in
    *ff142510204000*) : ;;
    *) fail "ExitProcess IAT call" ;;
esac
heap=$(u64 $((data+512)))
if [ "$heap" -lt $((0x402200)) ] || [ "$heap" -ge $((0x403000)) ]; then
    fail "heap pointer inside .rdata"
fi

echo "PE32+ structure OK: $FILE bytes: $size"
