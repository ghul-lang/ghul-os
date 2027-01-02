#!/usr/bin/env bash
# Starts ghul-os in QEMU, from the files beside this script. Type at the prompt, and `exit()` to shut the system down. To
# stop the machine instead, press Ctrl-A and then x.
#
#   MEMORY=<number>   how many megabytes of memory the machine has. The default is half of your computer's memory, but
#                     at least 3072 and at most 6144. With less than 1792, there might not be enough for the text editor
#                     to check ghūl source while other programs are running
#   PROCESSORS=<...>  the machine's processors (default: 1). This can be a number, such as 4, or say how many cores and
#                     hardware threads there are, such as 8,cores=4,threads=2. With more processors, several programs can
#                     run at the same time. Don't use more than your computer has
#   SCREEN=<display>  gtk shows the system's screen in a window, and none doesn't. By default, there is a window if you are in a
#                     desktop session and QEMU can open one, which needs the package qemu-system-gui. Without a window, the
#                     system doesn't have a screen, so it can't show pictures. With spice, you can view the screen from
#                     another computer: README.md, beside this script, says how. That needs the package
#                     qemu-system-modules-spice
#   SIZE=<width>x<height>
#                     the size of the system's screen in pixels, such as 1600x900. The width can be 1280 to 3840, and the
#                     height 720 to 2160. A width that isn't a multiple of 8 is rounded down. The default is 1280x800
#   SPICE_PORT=<port> the port for SCREEN=spice (default: 5930). Only programs on this computer can connect to it
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1

command -v qemu-system-x86_64 > /dev/null || { echo "QEMU isn't installed. On Debian or Ubuntu, install the package qemu-system-x86" >&2; exit 1; }
[[ -e /usr/share/OVMF/OVMF_CODE_4M.fd ]] || { echo "The UEFI firmware isn't installed. On Debian or Ubuntu, install the package ovmf" >&2; exit 1; }

if [[ -n "${SIZE:-}" ]]; then
    # The system changes the size of a screen that is narrower than this. A larger one needs more memory than this gives it.
    [[ "$SIZE" =~ ^([1-9][0-9]{2,3})x([1-9][0-9]{2,3})$ ]] && width="${BASH_REMATCH[1]}" height="${BASH_REMATCH[2]}" &&
        ((width >= 1280 && width <= 3840 && height >= 720 && height <= 2160)) || {
        echo "SIZE is '$SIZE', but it has to be a width from 1280 to 3840 and a height from 720 to 2160, such as 1600x900" >&2
        exit 1
    }
    # QEMU rounds a width down to a multiple of 8, but the firmware doesn't, and the picture is then skewed.
    width=$((width / 8 * 8))
fi

# The firmware clears the terminal when it starts. So wait after a message, to leave time to read it, and show all of the
# messages again at the end, with QEMU's own.
messages="$(mktemp)"
trap 'rm -f "$messages"' EXIT
tell() { echo "$1" | tee -a "$messages" >&2; }

accelerator=kvm
if [[ ! -r /dev/kvm || ! -w /dev/kvm ]]; then
    tell "You don't have access to /dev/kvm, so the system runs much more slowly."
    accelerator=tcg
fi

screen="${SCREEN:-}"
if [[ -z "$screen" ]]; then
    screen=none
    if [[ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
        tell "You aren't in a desktop session, so the system runs without a screen and can't show pictures."
    elif ! qemu-system-x86_64 -display help | grep -x gtk > /dev/null; then
        tell "QEMU can't open a window, so the system can't show pictures. On Debian or Ubuntu, install the package qemu-system-gui."
    else
        screen=gtk
    fi
fi

display=(-display "$screen")

# QEMU doesn't grab the keyboard for a click when there is a tablet, so Alt-F4 is for the window that QEMU is in. With X11, grab the
# keyboard while the pointer is over the window. With Wayland, GNOME asks about each grab, again and again. So QEMU only ignores
# requests to close its window there, and Ctrl-Alt-G grabs the keyboard.
if [[ "$screen" == gtk ]]; then
    [[ -n "${WAYLAND_DISPLAY:-}" && "${GDK_BACKEND:-}" != x11 ]] && display=(-display gtk,window-close=off) || display=(-display gtk,grab-on-hover=on)
fi
if [[ "$screen" == spice ]]; then
    # The same package has QEMU's spice-app display, which is in this list if the package is installed.
    qemu-system-x86_64 -display help | grep -x spice-app > /dev/null || {
        echo "QEMU can't use SPICE. On Debian or Ubuntu, install the package qemu-system-modules-spice" >&2
        exit 1
    }
    port="${SPICE_PORT:-5930}"
    display=(-display none -spice "port=$port,addr=127.0.0.1,disable-ticketing=on")
    echo "To see the screen, run this on this computer, or through an ssh tunnel: remote-viewer spice://localhost:$port" >&2
fi

# Without a screen, leave out the graphics card too. Programs then don't expect a screen that nobody can see, and the editor
# fits a terminal of 80 by 24 characters.
graphics=()
[[ "$screen" == none ]] && graphics=(-vga none)
# Two framebuffers have to fit in the memory, for page flipping.
[[ "$screen" != none && -n "${SIZE:-}" ]] && graphics=(-vga none -device "VGA,vgamem_mb=64,xres=$width,yres=$height")

# A tablet gives the system the place of the pointer, so that it follows yours and QEMU doesn't have to grab the mouse.
[[ "$screen" == none ]] || graphics+=(-device qemu-xhci,msix=off,msi=on -device usb-tablet)

if [[ -z "${MEMORY:-}" ]]; then
    MEMORY="$(awk '$1 == "MemTotal:" { print int($2 / 2048) }' /proc/meminfo)"
    MEMORY=$((MEMORY < 3072 ? 3072 : MEMORY > 6144 ? 6144 : MEMORY))
fi

[[ -s "$messages" || "$screen" == spice ]] && sleep 3

cp /usr/share/OVMF/OVMF_VARS_4M.fd vars.fd

# Use io_uring for the disk if QEMU can. With threads, QEMU 10.2.1 can miss a request to the disk. ../run.sh in the
# repository says more.
way=threads
timeout 10 qemu-system-x86_64 -machine none -display none -monitor stdio -serial none \
    -drive if=none,format=raw,read-only=on,aio=io_uring,file=vars.fd <<< quit > /dev/null 2>&1 && way=io_uring

qemu-system-x86_64 \
    -machine "q35,accel=$accelerator" -cpu qemu64,-svm,+rdrand,+smep,+umip -smp "${PROCESSORS:-1}" -m "$MEMORY" "${display[@]}" "${graphics[@]}" -net none -no-reboot \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file=vars.fd \
    -drive if=none,id=boot,format=raw,file=fat:rw:esp -device virtio-blk-pci,drive=boot,disable-legacy=off \
    -device isa-debug-exit,iobase=0x501,iosize=4 \
    -drive "if=none,id=disk,format=raw,aio=$way,file=shell.img" -device virtio-blk-pci,drive=disk,disable-legacy=on \
    -serial mon:stdio 2>> "$messages"
status=$?
[[ -s "$messages" ]] && { echo; cat "$messages"; } >&2

# The kernel writes a number to the device at 0x501 when it stops, and QEMU then exits with an odd status. That is 1 if
# the system shut down normally. 0 is for Ctrl-A and then x.
[[ $status -le 1 ]] || exit $status
