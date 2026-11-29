#!/usr/bin/env bash
# Pure-Bash structural checker for wasm32 modules emitted by zvux-wasm.
# It only uses od/grep (binutils/coreutils), never a compiler or runtime.
set -uo pipefail

f="$1"
if [ ! -f "$f" ]; then
    echo "FAIL wasm: missing $f"
    exit 1
fi

magic="$(od -An -tx1 -N8 "$f" | tr -d ' \n')"
if [ "$magic" != "0061736d01000000" ]; then
    echo "FAIL wasm: bad magic/version: $magic"
    exit 1
fi

size=$(wc -c < "$f")
if [ "$size" -lt 128 ]; then
    echo "FAIL wasm: file too small ($size bytes)"
    exit 1
fi

# Section ids must appear in ascending order: 1 type, 2 import, 3 function,
# 5 memory, 7 export, 10 code, 11 data.  A tiny Bash LEB128 reader does the walk.
ids=""
i=8
while [ "$i" -lt "$size" ]; do
    id_hex=$(od -An -tx1 -j "$i" -N1 "$f" | tr -d ' \n')
    id=$((16#$id_hex))
    ids="$ids $id"
    i=$((i+1))
    shiftn=0
    val=0
    while :; do
        b_hex=$(od -An -tx1 -j "$i" -N1 "$f" | tr -d ' \n')
        b=$((16#$b_hex))
        val=$((val + (b & 127) * (1 << shiftn)))
        shiftn=$((shiftn+7))
        i=$((i+1))
        if [ $((b & 128)) -eq 0 ]; then break; fi
    done
    i=$((i+val))
done

case "$ids" in
    " 1 2 3 5 7 10 11") ;;
    *)
        echo "FAIL wasm: unexpected section order:$ids"
        exit 1
        ;;
esac

# WASI imports and exports must be present as plain strings in the binary.
if ! grep -aq 'wasi_snapshot_preview1' "$f"; then
    echo "FAIL wasm: missing WASI import"
    exit 1
fi
if ! grep -aq '_start' "$f"; then
    echo "FAIL wasm: missing _start export"
    exit 1
fi

echo "wasm structure OK: $f bytes: $size sections:$ids"
exit 0
