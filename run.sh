#!/usr/bin/env bash
# Boots the built kernel in QEMU and prints its serial port. Ends with 0 if the kernel
# stopped itself normally. It has 20 seconds (TIMEOUT).
#
#   KVM=1   run on the processor directly, which needs access to /dev/kvm
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="${OUT:-$here/out}"

cp /usr/share/OVMF/OVMF_VARS_4M.fd "$out/vars.fd"

accelerator=tcg
[[ "${KVM:-}" == 1 ]] && accelerator=kvm

timeout --kill-after=5 "${TIMEOUT:-20}" qemu-system-x86_64 \
    -machine "q35,accel=$accelerator" -m 256 -display none -monitor none -net none -no-reboot \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file="$out/vars.fd" \
    -drive format=raw,file=fat:rw:"$out/esp" \
    -device isa-debug-exit,iobase=0x501,iosize=4 \
    -serial stdio < /dev/null | OUT="$out" "$here/where.sh"
status=${PIPESTATUS[0]}

case $status in
    1)   exit 0 ;;
    124) echo "run: the kernel didn't stop in time" >&2; exit 124 ;;
    *)   echo "run: the kernel stopped with status $(( (status - 1) / 2 ))" >&2; exit 1 ;;
esac
