#!/usr/bin/env bash
# Starts the shell on the system, types lines of ghūl, and checks what it shows.
#
# ../test.sh doesn't run this test, because it needs the compiler as a program for the system, and building that takes
# minutes and 5 GB of memory. If the compiler is already in $BUILT (default: ../out/compiler), it isn't built again.
# The rest takes about 2 minutes with KVM=1, and much longer without.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"
out="${OUT:-$root/out/shell}"
mkdir -p "$out"

"$here/system.sh" "$out/disk.img" "$root/tests/shell/notes.txt" "$root/tests/shell/programs" > "$out/system.log" 2>&1 || { tail -5 "$out/system.log"; exit 1; }

OUT="$out" PROGRAM="$root/src" RTTI=1 SERVICES="first display console disk files" \
    "$root/build.sh" > "$out/build.log" 2>&1 || { tail -5 "$out/build.log"; exit 1; }

# run.sh writes the whole output to `serial`. Compare only the lines that are left on the terminal, not each step of
# the typing.
OUT="$out" DISK="$out/disk.img" MEMORY=3072 TYPE="$root/tests/shell/lines-typed" TIMEOUT="${TIMEOUT:-900}" "$root/run.sh" > "$out/log" 2>&1 || true

LC_ALL=C awk -f "$here/shown.awk" "$out/log" | sed -e '1,/^BdsDxe: starting/d' -e '/ program+0x/d' -e '/^starting: /d' > "$out/shown"
tr -d '\r' < "$out/log" | grep -xF "starting: ghūl OS $SYSTEM_VERSION" > /dev/null || { echo "failed: shell/test.sh: the kernel didn't show its version"; exit 1; }
diff <(sed "s/VERSION$/$SYSTEM_VERSION/" "$root/tests/shell/lines-expected") "$out/shown" || { echo "failed: shell/test.sh"; exit 1; }
(cd "$out" && sha256sum --check --quiet "$root/tests/shell/lines-pictures") || {
    echo "failed: shell/test.sh: a picture has changed. Look at those in $out, and if they are right, put their sums in tests/shell/lines-pictures"
    exit 1
}
"$root/files/image.sh" "$out/disk.img" check
echo "passed: shell/test.sh"
