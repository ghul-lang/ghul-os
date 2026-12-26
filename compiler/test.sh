#!/usr/bin/env bash
# Tests the ghūl compiler as a program for the system. It runs from a disk there, and compiles a program that allocates
# more memory than it can have at once. The test then runs that program. The compiler's output has to be the same as on
# Linux.
#
# ../test.sh doesn't run this test, because building the compiler takes about 4 minutes and 5 GB of memory. If the
# compiler is already in $OUT, this doesn't build it again. The rest takes about 2 minutes.
#
#   GHUL_SOURCE   a checkout of the compiler (default: this fetches the source of the release that
#                 $GHUL_COMPILER is)
#   OUT           where to build (default: ../out/compiler)
#   KVM           1 to run on this computer's processor, which is faster
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="${OUT:-$root/out/compiler}"
tree="$out/tree"
disk="$out/disk.img"
mkdir -p "$out"

"$here/build.sh" "$out"

OUT="$out" PROGRAM="$root/src" RUN="$root/tests/links" \
    RTTI=1 SERVICES="first display console disk files" "$root/build.sh" > "$out/build.log" 2>&1 || { tail -5 "$out/build.log"; exit 1; }

"$here/tree.sh" "$tree" "$out/compiler/program.elf"
cd "$tree"
cp "$here/hello.ghul" .
printf '%s\n' -o made hello.ghul >> arguments

cp "$out/program/program.elf" steps-program
echo steps-program > start
cat > steps <<S
1200 compiler @arguments
16 made
S

"$GHUL_COMPILER" @arguments > "$out/linux.log" 2>&1 || { cat "$out/linux.log"; exit 1; }
mv made "$out/linux"

"$root/files/image.sh" "$disk" make 16384
for name in *; do "$root/files/image.sh" "$disk" put "$name" "$name"; done

echo "starting the system"
serial="$(OUT="$out" DISK="$disk" MEMORY=2048 TIMEOUT="${TIMEOUT:-600}" "$root/run.sh" 2>&1 | tr -d '\r' | sed '1,/^BdsDxe: starting/d')" || true
echo "$serial"

for line in 'compiler ExitStatus.EXITED(status = 0)' 'hello from a program built here: 4950' \
    'made ExitStatus.EXITED(status = 0)' 'first: steps-program exited with status 0'; do
    grep -qxF -- "$line" <<< "$serial" || { echo "failed: no line '$line'"; exit 1; }
done

"$root/files/image.sh" "$disk" get made "$out/here"
cmp "$out/here" "$out/linux" || { echo "failed: the compiler doesn't make the same as on Linux"; exit 1; }
echo "passed: compiler"
