#!/usr/bin/env bash
# Makes the archive that is attached to each release, for running the system without building it: the kernel, a disk with
# the shell, the compiler and the Rosetta Code programs, and start.sh, which starts them.
#
#   release/pack.sh <archive.tar.xz>
#
#   KERNEL   the kernel to use (default: this builds it)
#   BUILT    where the compiler for the system is. If it isn't there, this builds it, which takes minutes and 5 GB of
#            memory (default: out/compiler)
#   SMP      as for build.sh, but the default is "all"
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

archive="$(realpath -m "$1")"
work="$(mktemp -d "$root/out/release.XXXXXX")"
trap 'rm -rf "${work:?}"' EXIT
export BUILT="${BUILT:-$root/out/compiler}"

if [[ -z "${KERNEL:-}" ]]; then
    SMP="${SMP:-all}" OUT="$work/kernel" SERVICES="first display console disk files usb" PROGRAM="$root/src" RTTI=1 "$root/build.sh"
    KERNEL="$work/kernel/esp/EFI/BOOT/BOOTX64.EFI"
fi

to="$work/ghul-os"
mkdir -p "$to"/{esp/EFI/BOOT,licenses}
cp "$KERNEL" "$to/esp/EFI/BOOT/BOOTX64.EFI"

"$root/shell/rosetta.sh" "$work/rosetta"
"$root/shell/system.sh" "$to/shell.img" "$root/tests/shell/notes.txt" "$work/rosetta"

version="$(cat "$BUILT/compiler/from")"
# With GHUL_SOURCE, that is the path of the checkout instead of a version.
compiler_source="$root/out/fetched/ghul-$version"
[[ ! -d "$version" ]] || compiler_source="$version"
cp "$here/start.sh" "$to"
sed "s|COMPILER_VERSION|$version|g" "$here/README.md" > "$to/README.md"
cp "$root/LICENSE" "$to/licenses/ghul-os"
cp "$compiler_source/LICENSE" "$to/licenses/ghul"
cp "$root/fonts/OFL.txt" "$to/licenses/fonts"
cp "$work/rosetta/LICENSE" "$to/licenses/rosetta"

tar -C "$work" --owner=0 --group=0 -cf - ghul-os | xz -T0 > "$archive"
ls -l "$archive"
