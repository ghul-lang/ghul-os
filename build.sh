#!/usr/bin/env bash
# Builds the kernel as a UEFI application, out/esp/EFI/BOOT/BOOTX64.EFI.
#
#   GHUL_COMPILER   the native compiler (default: the newest ghul-cli has installed)
#   GHUL_LLVM       ghul-llvm (default: the newest in ghul's native gate cache)
#   GHUL_RUNTIME    a ghul-runtime checkout (default: ../ghul-runtime)
#   SOURCES         the program's files (default: src/*.ghul)
#   OUT             where to build (default: out)
#   NO_HEAP         stop: a kernel that allocates builds, and stops when it does
#                   (default: error, so that it doesn't build)
#   OPTIMISE        0 to 3 (default: 2)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/tools.sh"

out="${OUT:-$here/out}"
machine="$here/machine/x86-64"
mkdir -p "$out/esp/EFI/BOOT"

compile_object "$out" ${SOURCES:-"$here"/src/*.ghul}

as "$machine/start.s" -o "$out/start.o"
as "$machine/runtime.s" -o "$out/runtime.o"

objects=("$out/start.o" "$out/runtime.o" "$out/program.o")

if [[ "${NO_HEAP:-error}" == stop ]]; then
    as "$machine/no_heap.s" -o "$out/no_heap.o"
    objects+=("$out/no_heap.o")
fi

# -pie leaves only relative relocations, which start.s applies. -z defs makes
# anything the kernel lacks an error here.
ld -pie --no-dynamic-linker -z defs --gc-sections -e start -T "$machine/image.ld" \
    "${objects[@]}" -o "$out/kernel.elf"

objcopy -j .text -j .data -j .rela -j .reloc \
    -I elf64-x86-64 -O efi-app-x86_64 "$out/kernel.elf" "$out/esp/EFI/BOOT/BOOTX64.EFI"

echo "built $out/esp/EFI/BOOT/BOOTX64.EFI ($(stat -c %s "$out/esp/EFI/BOOT/BOOTX64.EFI") bytes)"
