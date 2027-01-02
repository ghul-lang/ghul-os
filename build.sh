#!/usr/bin/env bash
# Builds the kernel as a UEFI application, out/esp/EFI/BOOT/BOOTX64.EFI.
#
#   GHUL_COMPILER   the native compiler (default: the newest that ghul-cli has installed)
#   GHUL_LLVM       ghul-llvm (default: the newest in the cache of ghul's native tests)
#   GHUL_RUNTIME    a ghul-runtime checkout (default: ../ghul-runtime)
#   GHUL_LINK       ghul-link (default: ../ghul-link/command/out/native/ghul-link)
#   PROGRAM         the folder of the kernel to build (default: tests/kernels/hello). Its manifest names the sources,
#                   and one of those has to declare Kernel.run. The kernel that starts the system is src
#   RUN             a ghūl program for the kernel to run: its folder, or its sources and any assembly (default: none).
#                   It is linked as out/program/program.elf. The kernel has it under the name "program"
#   RTTI            1 if that program uses format/ and connection/
#   MODULES       ghūl sources that RUN can load while it runs, in the order that they use each other (default:
#                   none). RUN then has to be a single source. The kernel has each under the name of its source
#   SERVICES        the names of programs in services/ to include in the kernel (default: none)
#   DISK            a disk image to put in the kernel, for a machine without a virtio disk (default: none). The system
#                   then uses it from memory. files/image.sh and shell/system.sh make disk images
#   RESTART_SECONDS how long the kernel waits before it restarts a real PC, after it stops (default: 60)
#   TIME_LIMIT      how many seconds the kernel can run for before it stops, so that a real PC restarts even if a
#                   program hangs. It doesn't count while interrupts are off (default: 0, for no limit)
#   SERIAL_PORT     1 to use the serial port of a real PC that has a screen (default: 0). The kernel always uses the port
#                   in a virtual machine, or if there isn't a screen
#   SMP             which processors run processes: "all", "cores" for one hardware thread of each core, or "off" for
#                   only the first one (default: off). The kernel starts the others anyway
#   SCREEN_SIZE     how many pixels the kernel asks the firmware to give the screen, such as 3840x2160 (default: the
#                   firmware's choice, if that isn't too small or too large). If the kernel can change the size of the
#                   screen itself, it doesn't make it wider than this (default: as wide as the monitor says)
#   OUT             where to build (default: out)
#   OPTIMISE        0 to 3 (default: 2)
#   SYSTEM_VERSION  the version that the system shows when it starts (default: what the file VERSION says)
#   RACE_DELAY      the maximum of random delays, in microseconds, between steps where another processor or an interrupt can
#                   come in between, to find mistakes (default: 0)
#   COLLECT_EVERY   1 to collect at every allocation and overwrite what is freed, to find mistakes (default: 0)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/tools.sh"

case "${SMP:-off}" in
    off) smp=0 ;;
    cores) smp=1 ;;
    all) smp=2 ;;
    *) echo "build: SMP is off, cores or all, and not $SMP" >&2; exit 1 ;;
esac

out="${OUT:-$here/out}"
machine="$here/machine/x86-64"
mkdir -p "$out/esp/EFI/BOOT"

read_manifest "${PROGRAM:-$here/tests/kernels/hello}"

# ghul-llvm checks that these functions don't allocate. An interrupt can arrive while the kernel is allocating. The
# collector calls Memory.allocate and Memory.free. The callers of the others can't have a collection happen. The code
# that reports a fault mustn't allocate either, but that can't be checked, because LLVM can't tell that reading its
# text won't throw an exception.
NO_ALLOCATE="Machine.X86_64._interrupt Memory.allocate Memory.free Memory.allowed Kernel.write Kernel.is_restarting Checkpoints._allow" \
NO_ALLOCATE_EXTERNS="user_mode_leave port_in port_out port_out_word machine_clear machine_copy page_tables_forget model_register model_register_set timestamp \
    processor_object processors_stop processor_wake_idle machine_font machine_kept_text machine_time_limit machine_stop processor_id" \
    compile_object "$out" "${sources[@]}"

objects=("$out/program.o")
: > "$out/programs.inc"
echo ".asciz \"$SYSTEM_VERSION\"" > "$out/version.inc"

if [[ -n "${MODULES:-}" ]]; then
    build_modules "$out/program" "$RUN" $MODULES
    for file in $MODULES; do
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

if [[ -n "${DISK:-}" ]]; then
    echo "program \"disk-image\", \"$(realpath "$DISK")\"" >> "$out/programs.inc"
fi

size="${SCREEN_SIZE:-0x0}"
for file in "$machine"/{,common/}*.s; do
    object="$out/$(basename "$file" .s).o"
    as --defsym COLLECT_EVERY="${COLLECT_EVERY:-0}" --defsym RESTART_SECONDS="${RESTART_SECONDS:-60}" --defsym TIME_LIMIT="${TIME_LIMIT:-0}" --defsym RACE_DELAY="${RACE_DELAY:-0}" --defsym SMP="$smp" --defsym SERIAL_PORT="${SERIAL_PORT:-0}" --defsym SCREEN_WIDTH="${size%x*}" --defsym SCREEN_HEIGHT="${size#*x}" -I "$out" -I "$here" "$file" -o "$object"
    objects+=("$object")
done

# With -pie, the only relocations are relative ones, which start.s applies. With -z defs, it is an error if the kernel
# uses something that isn't defined.
ld -pie --eh-frame-hdr --no-dynamic-linker -z defs --gc-sections -e start -T "$machine/image.ld" \
    "${objects[@]}" -o "$out/kernel.elf"

# The kernel image only gets the sections that are named below, so code in any other section would be missing.
if other="$(readelf -SW "$out/kernel.elf" | grep ' AX ' | grep -v ' \.text ')"; then
    echo "machine/x86-64/image.ld has to place this code: $other" >&2
    exit 1
fi

objcopy -j .text -j .constants -j .data -j .eh_frame -j .eh_frame_hdr -j .rela -j .reloc \
    -I elf64-x86-64 -O efi-app-x86_64 "$out/kernel.elf" "$out/esp/EFI/BOOT/BOOTX64.EFI"

echo "built $out/esp/EFI/BOOT/BOOTX64.EFI ($(stat -c %s "$out/esp/EFI/BOOT/BOOTX64.EFI") bytes)"
