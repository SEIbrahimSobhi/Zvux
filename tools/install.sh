#!/usr/bin/env bash
# Zvux installer: builds the stage-0 compiler and installs the Bash driver.
# No package manager, libc, LLVM, GCC, Clang or linker is used by the compiler.
set -euo pipefail

usage() {
    echo "usage: $0 [PREFIX]   (default PREFIX=/usr/local)" >&2
    exit 2
}

[ "$#" -le 1 ] || usage
prefix="${1:-/usr/local}"
[ "$prefix" != "-h" ] || usage

root="$(cd "$(dirname "$0")/.." && pwd)"

command -v nasm >/dev/null 2>&1 || {
    echo "zvux-install: nasm is required to build the stage-0 compiler" >&2
    exit 1
}

make -C "$root" build/zvux0 >/dev/null

install -d "$prefix/bin" "$prefix/build" "$prefix/tools"
install -m 0755 "$root/build/zvux0" "$prefix/build/zvux0"
install -m 0755 "$root/tools/zvux" "$prefix/bin/zvux"
install -m 0755 "$root/tools/zxbundle.sh" "$prefix/tools/zxbundle.sh"
if [ -d "$root/stdlib" ]; then
    cp -R "$root/stdlib" "$prefix/stdlib"
fi

echo "installed: $prefix/bin/zvux"
echo "try: zvux --help"
