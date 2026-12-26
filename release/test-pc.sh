#!/usr/bin/env bash
# Checks an archive that pc.sh made: unpacks it, starts the system on a machine that only has a screen and a USB keyboard
# behind a hub, and runs one of the Rosetta Code programs.
#
#   release/test-pc.sh <archive.tar.xz>
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

work="$(mktemp -d)"
trap 'rm -rf "${work:?}"' EXIT
tar -C "$work" -xf "$1"

mkdir "$work/esp"
mv "$work/ghul-os-pc/EFI" "$work/esp"
cat > "$work/typed" <<'TYPED'
1> =>@ r u n shift-9 shift-apostrophe r o s e t t a slash s u d o k u shift-apostrophe shift-0 ret
puzzle:=>
1> =>@ e x i t shift-9 shift-0 ret
the first process exited with status 0=>@end
TYPED

if ! OUT="$work" PC=1 KVM="${KVM:-1}" TYPE="$work/typed" USB="usb-hub,port=1 usb-kbd,port=1.2" MEMORY=4096 TIMEOUT="${TIMEOUT:-300}" "$root/run.sh" > "$work/log" 2>&1 ||
    ! grep -q "the first process exited with status 0" "$work/log"; then
    tail -n 40 "$work/log" >&2
    [[ ! -s "$work/now.ppm" ]] || "$root/fonts/read.sh" "$work/now.ppm" >&2
    echo "failed: release/test-pc.sh" >&2
    exit 1
fi
echo "passed: release/test-pc.sh"
