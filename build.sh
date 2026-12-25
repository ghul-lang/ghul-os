#!/usr/bin/env bash
# Builds the kernel as a UEFI application, out/esp/EFI/BOOT/BOOTX64.EFI.
#
#   GHUL_COMPILER   the native compiler (default: the newest ghul-cli has installed)
#   GHUL_LLVM       ghul-llvm (default: the newest in ghul's native gate cache)
#   GHUL_RUNTIME    a ghul-runtime checkout (default: ../ghul-runtime)
#   PROGRAM         the folder of the kernel to build (default: tests/kernels/hello). The
#                   manifest there names its sources, one of which declares Kernel.run.
#                   src has the one that starts the system
#   RUN             the folder of a ghūl program for the kernel to run, or its sources and any
#                   assembly for it (default: none). It is linked as out/program/program.elf
#                   and held in the kernel as "program"
#   ADDITIONS       ghūl sources that RUN, which is one source, can load while it runs, in the order that
#                   they use each other (default: none). The kernel holds each under the name of its source
#   RTTI            1 if that program uses format/ and connection/
#   SERVICES        the names of programs in services/ for the kernel to have too
#   GHUL_LINK       ghul-link (default: ../ghul-link/command/out/native/ghul-link)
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

read_manifest "${PROGRAM:-$here/tests/kernels/hello}"

# An interrupt can arrive while the kernel allocates, the collector calls the next two, and
# what calls the last doesn't expect a collection. What reports a fault mustn't allocate
# either, but it can't be checked, because LLVM can't tell that reading its text won't throw.
NO_ALLOCATE="Machine.X86_64._interrupt Memory.take Memory.give_back Memory.allowed Kernel.write Marks._allow" \
NO_ALLOCATE_EXTERNS="program_leave port_in port_out machine_clear machine_copy page_tables_forget model_register model_register_set" \
    compile_object "$out" "${sources[@]}"

objects=("$out/program.o")
: > "$out/programs.inc"

if [[ -n "${ADDITIONS:-}" ]]; then
    build_additions "$out/program" "$RUN" $ADDITIONS
    for file in $ADDITIONS; do
        name="$(basename "$file" .ghul)"
        echo "program \"$name\", \"$out/program/$name.elf\"" >> "$out/programs.inc"
    done
    echo "program \"program\", \"$out/program/program.elf\"" >> "$out/programs.inc"
elif [[ -n "${RUN:-}" ]]; then
    build_program "$out/program" $RUN
    echo "program \"program\", \"$out/program/program.elf\"" >> "$out/programs.inc"
fi

for name in ${SERVICES:-}; do
    RTTI=1 build_program "$out/$name" "$here/services/$name"
    echo "program \"$name\", \"$out/$name/program.elf\"" >> "$out/programs.inc"
done

for file in "$machine"/{,common/}*.s; do
    object="$out/$(basename "$file" .s).o"
    as --defsym COLLECT_EVERY="${COLLECT_EVERY:-0}" -I "$out" "$file" -o "$object"
    objects+=("$object")
done

# -pie leaves only relative relocations, which start.s applies. -z defs makes
# anything the kernel lacks an error here.
ld -pie --eh-frame-hdr --no-dynamic-linker -z defs --gc-sections -e start -T "$machine/image.ld" \
    "${objects[@]}" -o "$out/kernel.elf"

# Only the sections named here are copied, so code in any other would be missing.
if other="$(readelf -SW "$out/kernel.elf" | grep ' AX ' | grep -v ' \.text ')"; then
    echo "machine/x86-64/image.ld has to place this code: $other" >&2
    exit 1
fi

objcopy -j .text -j .data -j .eh_frame -j .eh_frame_hdr -j .rela -j .reloc \
    -I elf64-x86-64 -O efi-app-x86_64 "$out/kernel.elf" "$out/esp/EFI/BOOT/BOOTX64.EFI"

echo "built $out/esp/EFI/BOOT/BOOTX64.EFI ($(stat -c %s "$out/esp/EFI/BOOT/BOOTX64.EFI") bytes)"
