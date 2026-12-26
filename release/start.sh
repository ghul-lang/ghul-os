#!/usr/bin/env bash
# Starts ghul-os in QEMU, from the files beside this script. Type at the prompt, and `exit()` to shut the system down. To
# stop the machine instead, press Ctrl-A and then x.
#
#   MEMORY=<number>   how many megabytes of memory the machine has (default: 3072). With less than 2560, some programs
#                     can't be compiled on the system
#   SCREEN=gtk        show the system's screen in a window too. This needs the package qemu-system-gui
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1

command -v qemu-system-x86_64 > /dev/null || { echo "QEMU isn't installed. On Debian or Ubuntu, install the package qemu-system-x86" >&2; exit 1; }
[[ -e /usr/share/OVMF/OVMF_CODE_4M.fd ]] || { echo "The UEFI firmware isn't installed. On Debian or Ubuntu, install the package ovmf" >&2; exit 1; }

accelerator=kvm
if [[ ! -r /dev/kvm || ! -w /dev/kvm ]]; then
    echo "You don't have access to /dev/kvm, so the system will run much more slowly." >&2
    accelerator=tcg
fi

cp /usr/share/OVMF/OVMF_VARS_4M.fd vars.fd

# Use io_uring for the disk if QEMU can. With threads, QEMU 10.2.1 can miss a request to the disk. ../run.sh in the
# repository says more.
way=threads
timeout 10 qemu-system-x86_64 -machine none -display none -monitor stdio -serial none \
    -drive if=none,format=raw,read-only=on,aio=io_uring,file=vars.fd <<< quit > /dev/null 2>&1 && way=io_uring

qemu-system-x86_64 \
    -machine "q35,accel=$accelerator" -cpu qemu64,+rdrand -m "${MEMORY:-3072}" -display "${SCREEN:-none}" -net none -no-reboot \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file=vars.fd \
    -drive if=none,id=boot,format=raw,file=fat:rw:esp -device virtio-blk-pci,drive=boot,disable-legacy=off \
    -device isa-debug-exit,iobase=0x501,iosize=4 \
    -drive "if=none,id=disk,format=raw,aio=$way,file=shell.img" -device virtio-blk-pci,drive=disk,disable-legacy=on \
    -serial mon:stdio
status=$?

# The kernel writes a number to the device at 0x501 when it stops, and QEMU then exits with an odd status. That is 1 if
# the system shut down normally. 0 is for Ctrl-A and then x.
[[ $status -le 1 ]] || exit $status
