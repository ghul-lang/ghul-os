#!/usr/bin/env bash
# Makes the directory that has what the system builds programs with: the compiler, the libraries' source,
# and the objects that every program has.
#
#   compiler/tree.sh <directory> <compiler>
#
# The compiler's arguments are in the file `arguments` there, but for the program to make and its own
# source files, which go after them. The objects are in `parts`.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

tree="$1"
machine="$root/machine/x86-64"

rm -rf "${tree:?}"
mkdir -p "$tree"/{parts,os/machine/x86-64,runtime/ghul-core,runtime/ghul-runtime}
cp "$2" "$tree/compiler"
cp -r "$root"/{common,program,bigint} "$tree/os"
cp -r "$machine/common" "$tree/os/machine/x86-64"
for name in ghul-core ghul-runtime; do cp -r "$GHUL_RUNTIME/$name/src" "$tree/runtime/$name"; done
rm -rf "$tree/os/bigint/tests"
find "$tree"/{os,runtime} -type f ! -name '*.ghul' -delete

# There is no assembler for the system, so that part of a program is assembled here.
for file in "$machine"/{common,program}/*.s; do
    as --defsym PROGRAM=1 --defsym COLLECT_EVERY=0 "$file" -o "$tree/parts/$(basename "$file" .s).o"
done

cd "$tree"
{
    printf '%s\n' --target native --x86-no-llvm --x86-no-runtime --x86-base "$PROGRAM_BASE" \
        --llvm-collector ghul --no-line-tables --optimise 1
    for file in parts/*.o; do printf '%s\n' --native-input "$file"; done
    printf '%s\n' --library-source "ghul-runtime@$(tr -d '[:space:]' < "$GHUL_RUNTIME/VERSION")=runtime"
    # As libraries, what they mean by a name doesn't change when the program defines something with it.
    for name in common program bigint machine/x86-64/common; do
        printf '%s\n' --library-source "${name//\//-}@0.0.0=os/$name"
    done
    find runtime os -name '*.ghul' | sort
} > arguments
