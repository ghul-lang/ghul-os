#!/usr/bin/env bash
# Starts the shell on the system, types lines of ghūl, and checks what it shows.
#
# This isn't one of the tests that ../test.sh runs, because it needs the compiler as a program for the system,
# which takes minutes and 8 GB of memory to build. It isn't built again if it is in $BUILT (default:
# ../out/compiler). The rest takes about 2 minutes with KVM=1, and much longer without.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$here/.."
out="${OUT:-$root/out/shell}"
mkdir -p "$out"

"$here/system.sh" "$out/disk.img" "$root/tests/shell/notes.txt" > "$out/system.log" 2>&1 || { tail -5 "$out/system.log"; exit 1; }

OUT="$out" PROGRAM="$root/src/system.ghul" RTTI=1 SERVICES="first console disk files" \
    "$root/build.sh" > "$out/build.log" 2>&1 || { tail -5 "$out/build.log"; exit 1; }

# Each line with the time since the start, which is only for whoever reads it.
OUT="$out" DISK="$out/disk.img" MEMORY=2048 TYPE="$root/tests/shell/lines-typed" TIMEOUT="${TIMEOUT:-900}" "$root/run.sh" 2>&1 \
    | tr -d '\r' | while IFS= read -r line; do echo "$EPOCHREALTIME $line"; done > "$out/timed" || true

sed 's/^[^ ]* //' "$out/timed" | sed -e '1,/^BdsDxe: starting/d' -e '/ program+0x/d' > "$out/shown"
diff "$root/tests/shell/lines-expected" "$out/shown" || { echo "failed: shell/test.sh"; exit 1; }
"$root/files/image.sh" "$out/disk.img" check
echo "passed: shell/test.sh"
