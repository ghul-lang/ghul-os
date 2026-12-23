#!/usr/bin/env bash
# Builds the kernel as a UEFI application, out/esp/EFI/BOOT/BOOTX64.EFI.
#
#   GHUL_COMPILER   the native compiler (default: the newest ghul-cli has installed)
#   GHUL_LLVM       ghul-llvm (default: the newest in ghul's native gate cache)
#   GHUL_RUNTIME    a ghul-runtime checkout (default: ../ghul-runtime)
#   PROGRAM         the file that declares Kernel.run (default: src/hello.ghul)
#   OUT             where to build (default: out)
#   OPTIMISE        0 to 3 (default: 2)
#   COLLECT_EVERY   1 to collect at every allocation and overwrite what is freed, or 0
#                   (the default)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/tools.sh"

out="${OUT:-$here/out}"
machine="$here/machine/x86-64"
mkdir -p "$out/esp/EFI/BOOT"

mapfile -t sources < <(ls "$here"/src/*.ghul "$machine"/*.ghul | grep -v '/hello\.ghul$')
compile_object "$out" "${sources[@]}" ${PROGRAM:-"$here/src/hello.ghul"}

objects=("$out/program.o")

for file in "$machine"/*.s; do
    object="$out/$(basename "$file" .s).o"
    as --defsym COLLECT_EVERY="${COLLECT_EVERY:-0}" "$file" -o "$object"
    objects+=("$object")
done

# -pie leaves only relative relocations, which start.s applies. -z defs makes
# anything the kernel lacks an error here.
ld -pie --eh-frame-hdr --no-dynamic-linker -z defs --gc-sections -e start -T "$machine/image.ld" \
    "${objects[@]}" -o "$out/kernel.elf"

objcopy -j .text -j .data -j .eh_frame -j .eh_frame_hdr -j .rela -j .reloc \
    -I elf64-x86-64 -O efi-app-x86_64 "$out/kernel.elf" "$out/esp/EFI/BOOT/BOOTX64.EFI"

echo "built $out/esp/EFI/BOOT/BOOTX64.EFI ($(stat -c %s "$out/esp/EFI/BOOT/BOOTX64.EFI") bytes)"
