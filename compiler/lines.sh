#!/usr/bin/env bash
# Has the compiler that stays running compile lines on the system, each as a cell of one session, and the program that is the
# first cell load and run each. It shows how long each took.
#
# This isn't one of the tests that ../test.sh runs, because it needs the compiler as a program for the system, which takes
# minutes and 8 GB of memory to build. It isn't built again if it is in $BUILT (default: ../out/compiler).
#
#   OUT           where to build (default: ../out/lines)
#   KVM           1 to use this machine's processor. Without it this takes very long
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="${OUT:-$root/out/lines}"
built="${BUILT:-$root/out/compiler}"
tree="$out/system"
mkdir -p "$out" "$built"

"$here/build.sh" "$built"
"$here/tree.sh" "$tree" "$built/compiler/program.elf"
rm "$tree/compiler"
cp "$built/compiler/server.elf" "$tree/compiler-server"

# What the first cell has besides what every program does.
mkdir -p "$tree"/{lines,os/shell,os/services}
cp -r "$root"/{format,connection} "$tree/os"
rm -rf "${tree:?}"/os/{format,connection}/tests
cp "$root"/shell/{compiler,tools,output,calls}.ghul "$tree/os/shell"
cp "$root"/services/{files/files,console/terminal}.ghul "$tree/os/services"
find "$tree/os" -type f ! -name '*.ghul' -delete
cp "$root/tests/lines/program.ghul" "$tree/lines"
as --defsym PROGRAM=1 "$root/machine/x86-64/session/session.s" -o "$tree/parts/session.o"

cd "$tree"
{
    # Only the first cell has the objects, and each is told where it goes.
    sed -e '/^--native-input$/,+1d' -e '/^--x86-base$/,+1d' -e '/^--optimise$/{n;s/.*/0/}' arguments
    for name in format connection shell services; do printf '%s\n' --library-source "$name@0.0.0=os/$name"; done
    echo --rtti-roots
    find os/{format,connection,shell,services} -name '*.ghul' | sort
} > library-arguments
{ printf '%s\n' --cell-link 0 --x86-base "$PROGRAM_BASE"; cat library-arguments; } > server-arguments

objects=()
for file in parts/*.o; do objects+=(--native-input "$file"); done
"$GHUL_COMPILER" @server-arguments "${objects[@]}" -o "$out/program.elf" lines/program.ghul > "$out/program.log" 2>&1 || { tail -5 "$out/program.log"; exit 1; }
cp "$out/program.symbols" lines

"$root/files/image.sh" "$out/disk.img" make 16384
"$root/files/image.sh" "$out/disk.img" put system "$tree"
"$root/files/image.sh" "$out/disk.img" put lines "$out/program.elf"
echo lines > "$out/start"
"$root/files/image.sh" "$out/disk.img" put start "$out/start"

OUT="$out" PROGRAM="$root/src" RTTI=1 SERVICES="first console disk files" "$root/build.sh" > "$out/build.log" 2>&1 || { tail -5 "$out/build.log"; exit 1; }
OUT="$out" DISK="$out/disk.img" MEMORY=4096 TIMEOUT="${TIMEOUT:-900}" "$root/run.sh" 2>&1 | tr -d '\r' | sed '1,/^BdsDxe: starting/d' | tee "$out/shown" || true

while IFS= read -r line; do
    # Unquoted, so that * matches anything.
    found=
    while IFS= read -r had; do [[ "$had" == $line ]] && found=1; done < "$out/shown"
    [[ -n "$found" ]] || { echo "failed: compiler/lines.sh: no line '$line'"; exit 1; }
done < "$root/tests/lines/expected"
echo "passed: compiler/lines.sh"
