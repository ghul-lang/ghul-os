#!/usr/bin/env bash
# Boots the built kernel in QEMU and prints its serial port. Ends with 0 if the kernel
# stopped itself normally. It has 20 seconds (TIMEOUT).
#
#   KVM=1        run on the processor directly, which needs access to /dev/kvm
#   KEYBOARD=1   send what is typed to the serial port, with no limit on time. Ctrl-A and then x
#                stops the machine
#   DISK=<file> a disk for the machine, which the file has every byte of, and DISK2 a second
#   MEMORY=<number>  megabytes of memory, 256 if this isn't given
#   TYPE=<file>  type what the file says. Each line is what to wait for, if anything, => and what to type then,
#                with \n and the like as printf has them. @name takes a picture of the screen, out/name.ppm,
#                and `@ a shift-b ctrl-c` presses those keys, named as QEMU's sendkey has them. Among them, move:30:-5 moves
#                the mouse to the right and up, and button:1 holds its left button, 2 the middle one, 4 the right, and 0 none
#   SCREEN=<display>  show the screen in a window, with QEMU's name for how, such as gtk or vnc=:1. Type in the window, or
#                with KEYBOARD=1 at the serial port too
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="${OUT:-$here/out}"

cp /usr/share/OVMF/OVMF_VARS_4M.fd "$out/vars.fd"

accelerator=tcg
[[ "${KVM:-}" == 1 ]] && accelerator=kvm

# With its usual way to use a file, QEMU 10.2.1 can miss the first request that a disk gets after the program that drove it was
# stopped with one under way, and the machine then waits for ever. It doesn't with io_uring, which a container may not allow.
# QEMU 10.0.13 doesn't have this problem.
way=threads
timeout 10 qemu-system-x86_64 -machine none -display none -monitor stdio -serial none \
    -drive "if=none,format=raw,read-only=on,aio=io_uring,file=$out/vars.fd" <<< quit > /dev/null 2>&1 && way=io_uring

disk=()
[[ -n "${DISK:-}" ]] && disk=(-drive "if=none,id=disk,format=raw,aio=$way,file=$DISK" -device virtio-blk-pci,drive=disk,disable-legacy=on)
[[ -n "${DISK2:-}" ]] && disk+=(-drive "if=none,id=disk2,format=raw,aio=$way,file=$DISK2" -device virtio-blk-pci,drive=disk2,disable-legacy=on)

# QEMU's own commands come from a pipe, for the pictures.
serial=(-serial stdio -monitor none)
if [[ -n "${TYPE:-}" ]]; then
    rm -f "$out"/monitor.{in,out}; mkfifo "$out"/monitor.{in,out}
    serial=(-serial stdio -chardev "pipe,id=monitor,path=$out/monitor" -mon chardev=monitor)
fi
[[ "${KEYBOARD:-}" == 1 ]] && serial=(-serial mon:stdio)

# The kernel is loaded from a virtio disk because the firmware can wait for ever for one on the
# machine's SATA controller, when the computer is busy. The kernel leaves it alone, since a disk
# with disable-legacy=off has another number.
machine() {
    timeout --foreground --kill-after=5 "$1" qemu-system-x86_64 \
        -machine "q35,accel=$accelerator" -m "${MEMORY:-256}" -display "${SCREEN:-none}" -net none -no-reboot \
        -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
        -drive if=pflash,format=raw,file="$out/vars.fd" \
        -drive if=none,id=boot,format=raw,file=fat:rw:"$out/esp" -device virtio-blk-pci,drive=boot,disable-legacy=off \
        -device isa-debug-exit,iobase=0x501,iosize=4 \
        "${disk[@]}" "${serial[@]}"
}

# take_picture <file>: once two that follow each other are the same, because the screen can be drawn on a little
# after the text is on the serial port.
take_picture() {
    local i
    rm -f "$1.before"
    for ((i = 0; i < 50; i++)); do
        take_one_picture "$1" || return
        cmp -s "$1" "$1.before" && break
        mv "$1" "$1.before"
        sleep 0.3
    done
    rm -f "$1.before"
}

# The start of the file says how much there is of it, three bytes to a pixel.
take_one_picture() {
    local kind width height most i
    rm -f "$1"
    echo "screendump $1" > "$out/monitor.in"
    for ((i = 0; i < 100; i++)); do
        sleep 0.1
        [[ -s "$1" ]] || continue
        { read -r kind; read -r width height; read -r most; } < "$1"
        [[ "$(stat -c %s "$1")" == $((${#kind} + ${#width} + ${#height} + ${#most} + 4 + width * height * 3)) ]] && return
    done
    echo "run: no picture of the screen" >&2
    return 1
}

# press <key, move or button>...
press() {
    local key
    for key in "$@"; do
        case "$key" in
            move:*)   key="${key#*:}"; echo "mouse_move ${key%:*} ${key#*:}" ;;
            button:*) echo "mouse_button ${key#*:}" ;;
            *)        echo "sendkey $key 20" ;;
        esac > "$out/monitor.in"
        sleep 0.1
    done
}

# Types each text once what it waits for is on the serial port, after where the last was.
type_from() {
    local line wait text at=0 found
    while IFS= read -r line; do
        wait="${line%%=>*}"; text="${line#*=>}"
        found=0
        # For as long as the machine runs, because what it does first can take minutes.
        [[ -n "$wait" ]] && while true; do
            found="$(tail -c +$((at + 1)) "$out/serial" | LC_ALL=C grep -abo -F -m1 -- "$wait" | head -1)"
            [[ -n "$found" ]] && break
            [[ -e "$out/typing" ]] || return
            sleep 0.1
        done
        at=$((at + ${found%%:*} + ${#wait}))
        if [[ "$text" == "@ "* ]]; then press ${text#@ }; elif [[ "$text" == @* ]]; then take_picture "$out/${text#@}.ppm"; else printf "$text"; fi
    done < "$1"

    # Until the machine stops, since the end of its input may mean something.
    while [[ -e "$out/typing" ]]; do sleep 0.1; done
}

if [[ "${KEYBOARD:-}" == 1 || ( -n "${SCREEN:-}" && -z "${TYPE:-}" ) ]]; then
    machine 0
    status=$?
elif [[ -n "${TYPE:-}" ]]; then
    : > "$out/serial"; : > "$out/typing"
    type_from "$TYPE" | { machine "${TIMEOUT:-20}"; status=$?; rm "$out/typing"; exit $status; } | tee "$out/serial" | OUT="$out" "$here/where.sh"
    status=${PIPESTATUS[1]}
else
    machine "${TIMEOUT:-20}" < /dev/null | OUT="$out" "$here/where.sh"
    status=${PIPESTATUS[0]}
fi

case $status in
    1)   exit 0 ;;
    124) echo "run: the kernel didn't stop in time" >&2; exit 124 ;;
    *)   echo "run: the kernel stopped with status $(( (status - 1) / 2 ))" >&2; exit 1 ;;
esac
