#!/usr/bin/env bash
# Makes the archive for starting the system on a real PC from a USB stick, from one that pack.sh made. Everything is in
# the kernel, including the disk, and the archive also has an empty ghul-os.files for the files in saved/. To keep the kernel small, the disk only has the Rosetta Code programs that are rated highest,
# and less free space.
#
#   release/pc.sh <ghul-os-x86-64.tar.xz> <archive.tar.xz>
#
#   BUILT   as for pack.sh
#   SMP     as for build.sh, but the default is "all"
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

archive="$(realpath -m "$2")"
work="$(mktemp -d "$root/out/release-pc.XXXXXX")"
trap 'rm -rf "${work:?}"' EXIT
tar -C "$work" -xf "$1"

INTEREST=4 "$root/shell/rosetta.sh" "$work/rosetta"
FREE=14 "$root/shell/system.sh" "$work/disk.img" "$root/tests/shell/notes.txt" "$work/rosetta"

SMP="${SMP:-all}" OUT="$work/kernel" SERVICES="first display console disk files usb network mount" PROGRAM="$root/src" RTTI=1 DISK="$work/disk.img" "$root/build.sh"

to="$work/ghul-os-pc"
mkdir -p "$to/EFI/BOOT"
cp "$work/kernel/esp/EFI/BOOT/BOOTX64.EFI" "$to/EFI/BOOT"
mv "$work/ghul-os/licenses" "$to"
"$root/files/image.sh" "$to/ghul-os.files" make 16384
{
    cat "$here/README-pc.md"
    echo
    sed -n '/^## licenses/,$p' "$work/ghul-os/README.md"
} > "$to/README.md"

tar -C "$work" --owner=0 --group=0 -cf - ghul-os-pc | xz -T0 > "$archive"
ls -l "$archive"
