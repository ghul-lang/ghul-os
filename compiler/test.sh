#!/usr/bin/env bash
# Builds the ghūl compiler as a program for the system. There, from a disk, that compiles a program,
# ghul-link links it, and it is started. What the compiler makes there has to be what it makes on Linux.
#
# This isn't one of the tests that ../test.sh runs, because building the compiler takes about 4 minutes
# and 8 GB of memory. The rest takes about 2 minutes. The compiler isn't built again if it is in $OUT.
#
#   GHUL_SOURCE   a checkout of the compiler (default: the release below, fetched)
#   OUT           where to build (default: ../out/compiler)
#   KVM           1 to use this machine's processor
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

SOURCE_VERSION=97.16.0

out="${OUT:-$root/out/compiler}"
tree="$out/tree"
machine="$root/machine/x86-64"
disk="$out/disk.img"
mkdir -p "$out"

if [[ ! -e "$out/compiler/program.elf" ]]; then
    [[ -n "${GHUL_SOURCE:-}" ]] || GHUL_SOURCE="$(fetched ghul "$SOURCE_VERSION")"
    "$GHUL_SOURCE/build/llvm-self-sources.sh" "$out/lists" "$GHUL_RUNTIME"

    echo "building the compiler"
    RTTI=1 OPTIMISE=1 build_program "$out/compiler" "$root"/library/*.{ghul,s} "$root/services/files/files.ghul" \
        --underscore-access legacy "@$out/lists/sources.rsp"
fi

link="$(cd "$(dirname "$GHUL_LINK")/../../.." && pwd)"
RTTI=1 build_program "$out/link" "$link"/{src,command}/*.ghul "$root"/library/*.{ghul,s} "$root/services/files/files.ghul"

OUT="$out" PROGRAM="$root/src/system.ghul" RUN="$root/services/files/files.ghul $root/tests/links/steps.ghul" \
    RTTI=1 SERVICES="first console disk files" "$root/build.sh" > "$out/build.log" 2>&1 || { tail -5 "$out/build.log"; exit 1; }

# What goes on the disk. There is no assembler for the system, so that part of a program is assembled here.
rm -rf "${tree:?}"
mkdir -p "$tree"/{parts,os/machine/x86-64,runtime/ghul-core,runtime/ghul-runtime}
cp "$out/compiler/program.elf" "$tree/compiler"
cp "$out/link/program.elf" "$tree/link"
cp "$here/hello.ghul" "$tree"
cp -r "$root"/{common,program,bigint,uncollected} "$tree/os"
cp -r "$machine/common" "$tree/os/machine/x86-64"
for name in ghul-core ghul-runtime; do cp -r "$GHUL_RUNTIME/$name/src" "$tree/runtime/$name"; done
rm -rf "$tree/os/bigint/tests"
find "$tree"/{os,runtime} -type f ! -name '*.ghul' -delete

for file in "$machine"/{common,program}/*.s "$root/uncollected/memory.s"; do
    as --defsym PROGRAM=1 --defsym COLLECT_EVERY=0 "$file" -o "$tree/parts/$(basename "$file" .s).o"
done

cd "$tree"
{
    printf '%s\n' --target native --x86-object --no-line-tables --optimise 1 -o parts/program.o
    printf '%s\n' --library-source "ghul-runtime@$(tr -d '[:space:]' < "$GHUL_RUNTIME/VERSION")=runtime"
    for name in common program machine/x86-64/common; do
        printf '%s\n' --library-source "${name//\//-}@0.0.0=os/$name"
    done
    find runtime os -name '*.ghul' | sort
    echo hello.ghul
} > arguments

cp "$out/program/program.elf" steps-program
echo steps-program > start
cat > steps <<S
1200 compiler @arguments
96 link --base 0x8000000000 -o made $(echo parts/*.o) parts/program.o
16 made
S

"$GHUL_COMPILER" @arguments > "$out/linux.log" 2>&1 || { cat "$out/linux.log"; exit 1; }
mv parts/program.o "$out/linux.o"

"$root/files/image.sh" "$disk" make 16384
for name in *; do "$root/files/image.sh" "$disk" put "$name" "$name"; done

echo "starting the system"
serial="$(OUT="$out" DISK="$disk" MEMORY=2048 TIMEOUT="${TIMEOUT:-600}" "$root/run.sh" 2>&1 | tr -d '\r' | sed '1,/^BdsDxe: starting/d')" || true
echo "$serial"

for line in 'compiler Ending.EXITED(status = 0)' 'link Ending.EXITED(status = 0)' 'hello from a program built here' \
    'made Ending.EXITED(status = 0)' 'first: steps-program ended with 0'; do
    grep -qxF -- "$line" <<< "$serial" || { echo "failed: no line '$line'"; exit 1; }
done

"$root/files/image.sh" "$disk" get parts/program.o "$out/here.o"
cmp "$out/here.o" "$out/linux.o" || { echo "failed: the compiler doesn't make the same as on Linux"; exit 1; }
echo "passed: compiler"
