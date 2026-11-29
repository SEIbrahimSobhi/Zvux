#!/usr/bin/env bash
# Zvux source bundler: expands `import "path.zx"` lines into one .zx file.
# Pure bash + coreutils; no Python, no compiler changes, no runtime dependency.
set -euo pipefail

usage() {
    echo "usage: $0 MAIN.zx [-o OUT.zx]" >&2
    exit 2
}

main=""
out=""
while [ "$#" -gt 0 ]; do
    case "$1" in
        -o)
            [ "$#" -ge 2 ] || usage
            out="$2"
            shift 2
            ;;
        -h|--help)
            usage
            ;;
        *)
            main="$1"
            shift
            ;;
    esac
done
[ -n "$main" ] || usage

root="$(cd "$(dirname "$0")/.." && pwd)"
declare -A seen=()

emit_file() {
    local path="$1" canon dir line dep resolved
    if [[ "$path" = /* ]]; then
        canon="$path"
    else
        canon="$(cd "$(dirname "$path")" && pwd)/$(basename "$path")"
    fi
    if [ -n "${seen[$canon]:-}" ]; then
        return
    fi
    seen["$canon"]=1
    dir="$(dirname "$canon")"

    while IFS= read -r line || [ -n "$line" ]; do
        if [[ "$line" =~ ^[[:space:]]*import[[:space:]]+\"([^\"]+)\"[[:space:]]*\;?[[:space:]]*$ ]]; then
            dep="${BASH_REMATCH[1]}"
            resolved=""
            if [ -f "$dir/$dep" ]; then
                resolved="$dir/$dep"
            elif [ -f "$root/$dep" ]; then
                resolved="$root/$dep"
            elif [ -f "$root/stdlib/$dep" ]; then
                resolved="$root/stdlib/$dep"
            else
                echo "zxbundle: cannot find import \"$dep\" from $canon" >&2
                exit 1
            fi
            emit_file "$resolved"
        else
            printf '%s\n' "$line"
        fi
    done < "$canon"
}

if [ -n "$out" ]; then
    emit_file "$main" > "$out"
else
    emit_file "$main"
fi
