#!/usr/bin/env bash
# Has the compiler that stays running compile 60 programs on the system, and checks that each is what a compiler
# started for it makes. It shows how long each took, and how much memory the compiler has left.
#
# This isn't one of the tests that ../test.sh runs, because it needs the compiler as a program for the system, which takes
# minutes and 5 GB of memory to build. It isn't built again if it is in $BUILT (default: ../out/compiler).
#
#   OUT           where to build (default: ../out/serves)
#   KVM           1 to use this machine's processor. Without it this takes very long
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="${OUT:-$root/out/serves}"
mkdir -p "$out"

"$root/shell/system.sh" "$out/disk.img" > "$out/system.log" 2>&1 || { tail -5 "$out/system.log"; exit 1; }
OUT="$out" PROGRAM="$root/src" RUN="$root/tests/serves" RTTI=1 SERVICES="first console disk files" \
    "$root/build.sh" > "$out/build.log" 2>&1 || { tail -5 "$out/build.log"; exit 1; }

echo serves > "$out/start"
"$root/files/image.sh" "$out/disk.img" put start "$out/start"
"$root/files/image.sh" "$out/disk.img" put serves "$out/program/program.elf"

OUT="$out" DISK="$out/disk.img" MEMORY=4096 TIMEOUT="${TIMEOUT:-900}" "$root/run.sh" 2>&1 | tr -d '\r' | sed '1,/^BdsDxe: starting/d' | tee "$out/shown" || true
grep -qxF "60 programs, 8 of 10 kinds made, 0 different" "$out/shown" || { echo "failed: compiler/serves.sh"; exit 1; }
echo "passed: compiler/serves.sh"
