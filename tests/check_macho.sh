#!/usr/bin/env bash
# Pure-Bash structural check for a Mach-O 64 ARM64 executable emitted by zvux-macho.
set -u
f="$1"
if [ ! -f "$f" ]; then echo "FAIL macho: missing $f"; exit 1; fi

byte() { od -An -tu1 -j "$2" -N1 "$f" | tr -d ' \n'; }
u32() {
    local a b c d
    a=$(byte "$f" "$1"); b=$(byte "$f" $(( $1 + 1 )))
    c=$(byte "$f" $(( $1 + 2 ))); d=$(byte "$f" $(( $1 + 3 )))
    echo $(( a + 256 * b + 65536 * c + 16777216 * d ))
}
u64() {
    local lo hi
    lo=$(u32 "$1"); hi=$(u32 $(( $1 + 4 )))
    echo $(( lo + 4294967296 * hi ))
}
str4() {
    local i c s=""
    for i in 0 1 2 3; do
        c=$(byte "$f" $(( $1 + i )))
        s+="$(printf "\\$(printf '%03o' "$c")")"
    done
    printf '%s' "$s"
}
fail() { echo "FAIL macho: $1"; exit 1; }

size=$(stat -c %s "$f")
[ "$size" -ge 4096 ] || fail "file too small ($size)"

[ "$(u32 0)" -eq "$((0xFEEDFACF))" ] || fail "bad magic"
[ "$(u32 4)" -eq "$((0x0100000C))" ] || fail "not ARM64 cputype"
[ "$(u32 12)" -eq 2 ] || fail "not MH_EXECUTE"
[ "$(u32 16)" -eq 3 ] || fail "expected 3 load commands"
[ "$(u32 20)" -eq 168 ] || fail "bad sizeofcmds"

[ "$(u32 32)" -eq "$((0x19))" ] || fail "missing __TEXT segment"
[ "$(str4 40)" = "__TE" ] || fail "bad __TEXT name"
[ "$(u32 104)" -eq "$((0x19))" ] || fail "missing __DATA segment"
[ "$(str4 112)" = "__DA" ] || fail "bad __DATA name"
[ "$(u32 176)" -eq "$((0x80000028))" ] || fail "missing LC_MAIN"

entry=$(u32 184)
[ "$entry" -ge 512 ] && [ "$entry" -lt "$size" ] || fail "bad entry offset $entry"

# First emitted instruction is a branch over the function bodies. Its
# immediate grows with the number of function bodies, so check the opcode and
# require a forward offset instead of assuming a fixed displacement.
entry_word=$(u32 512)
[ $(( entry_word & 0xFC000000 )) -eq "$((0x14000000))" ] || fail "missing entry branch"
[ $(( entry_word & 0x03FFFFFF )) -ge 2 ] || fail "entry branch is not forward"

# The bump allocator lives in a zero-filled tail of __DATA.
data_vmsize=$(u64 136)
data_filesz=$(u64 152)
[ "$data_vmsize" -gt "$data_filesz" ] || fail "no zero-filled arena in __DATA"
arena_off=$data_filesz
rem=$(( arena_off & 4095 ))
if [ "$rem" -ne 0 ]; then arena_off=$(( arena_off + 4096 - rem )); fi
heap=$(u64 $(( 4096 + data_filesz - 8 )))
expect=$(( 0x410000 + arena_off ))
[ "$heap" -eq "$expect" ] || fail "bad heap pointer $heap (want $expect)"

echo "macho structure OK: $f bytes: $size entry: 0x$(printf %x "$entry")"
