#!/usr/bin/env bash
# Runs the kernel that build.sh made in QEMU, and prints what it writes to the serial port. Exits with 0 if the kernel
# stopped itself normally. It is stopped after 20 seconds, or TIMEOUT.
#
#   KVM=1             run it on this computer's processor, which is faster. This needs access to /dev/kvm
#   KEYBOARD=1        send what you type to the serial port, without a time limit. Press Ctrl-A and then x to stop
#                     the machine
#   DISK=<file>       a file to use as the machine's disk. DISK2 is a second one
#   MEMORY=<number>   how many megabytes of memory the machine has (default: 256)
#   PROCESSORS=<...>  the machine's processors, as for QEMU's -smp option, such as 4,cores=2,threads=2 (default: 1)
#   SCREEN=<display>  show the screen in a window. The value is for QEMU's -display option, such as gtk or vnc=:1.
#                     With spice, a SPICE viewer on this computer can connect to port 5930, or to SPICE_PORT
#                     Type in the window, or with KEYBOARD=1 at the serial port too
#   SCREEN_MEMORY=<n> how many megabytes of memory the screen has. A screen of 3840 by 2160 pixels needs 64
#   SIZE=<width>x<height>
#                     the size of the screen in pixels, such as 1600x900. The width can be 1280 to 3840. The
#                     default is QEMU's, which is 1280x800. A width that isn't a multiple of 8 is rounded down
#   NO_SCREEN=1       run it on a machine that doesn't have a screen
#   PC=1              run it on a machine that is more like a real PC: it has a screen and a keyboard, but no serial
#                     port, no original timer, and nothing that lets the kernel end QEMU. The processor doesn't say that
#                     it is virtual. This needs TYPE or SCREEN, and with TYPE:
#                       the text to wait for is looked for on the screen, and text to type has to be keys
#                       it prints the text on the screen each time it takes a screenshot, and stops after the last line
#                       `log` prints the log that the kernel keeps in memory, and `restart` waits until it restarts
#   PORT=1            with PC=1 and TYPE, add a serial port, and save what is written to it as out/port
#   NETWORK=<...>     add a network card. The value says what it is connected to, and is for QEMU's -netdev option, such as
#                     user for a network that QEMU makes
#   NETWORK_CARD=igb  make it an Intel card instead of a virtio card
#   NO_LINK=1         add another NIC like it before it, which doesn't have a link. This needs NETWORK_CARD=igb and TYPE
#   USB=<devices>     add a USB controller and these of QEMU's devices, such as "usb-kbd usb-mouse"
#   USB_OPTIONS=<...> more options for the controller, such as p3=0 to leave out the ports for the fastest devices
#   TABLET=1          add a USB controller with a tablet, which gives the system the place of the host's pointer. QEMU then doesn't
#                     have to grab the mouse. This is the default with SCREEN, unless USB is set. TABLET=0 leaves it out.
#                     The system needs the service `usb` for it, and uses the PS/2 mouse without that
#   STICK=<file>      a file to use as a USB stick. USB can say where to plug it in: usb-storage,drive=stick,id=stick,port=1
#   RESETS=1          start the system again when the machine restarts, with what was in its memory. Otherwise QEMU ends then
#   TYPE=<file>       type what the file says. Each line is <text to wait for>=><what to do>. The first part can be
#                     empty, or @<x>,<y>:<text> to wait for text in a terminal's window whose contents start there. It
#                     looks for the text after what the last line waited for, or with any: before the text, in the whole
#                     output. The second can be:
#                       text to type, with \n and other escapes as in printf
#                       @name, to take a screenshot, as out/name.ppm
#                       !command, to give QEMU's monitor a command, such as !quit to turn the machine off at once
#                       @ and a space, then keys to press, with their names in QEMU's sendkey command, such as
#                       `@ a shift-b ctrl-c`. move:30:-5 there moves the mouse to the right and up. button:1 holds its
#                       left button, button:2 the right one, button:4 the middle one, and button:0 none.
#                       wait:3 waits for 3 seconds before the next key.
#                       With TABLET=1, place:0:32767 puts the pointer at a place. 32767 is the right or the bottom
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="${OUT:-$here/out}"

cp /usr/share/OVMF/OVMF_VARS_4M.fd "$out/vars.fd"

# QEMU ends when the machine restarts, unless RESETS is set.
on_reset=(-no-reboot)
[[ "${RESETS:-}" == 1 ]] && on_reset=()

accelerator=tcg
[[ "${KVM:-}" == 1 ]] && accelerator=kvm

# Choose how QEMU uses the disk's file. With threads, which is the default, QEMU 10.2.1 can miss the first request to
# a disk after the program that was driving it was stopped during a request. The machine then waits forever. This
# doesn't happen with io_uring, but some containers don't allow that. QEMU 10.0.13 doesn't have the problem.
way=threads
timeout 10 qemu-system-x86_64 -machine none -display none -monitor stdio -serial none \
    -drive "if=none,format=raw,read-only=on,aio=io_uring,file=$out/vars.fd" <<< quit > /dev/null 2>&1 && way=io_uring

disk=()
screen=()
if [[ -n "${SIZE:-}" ]]; then
    [[ "$SIZE" =~ ^([1-9][0-9]{2,3})x([1-9][0-9]{2,3})$ ]] && ((BASH_REMATCH[1] >= 1280 && BASH_REMATCH[1] <= 3840)) || {
        echo "run: SIZE is '$SIZE', but it has to be a width from 1280 to 3840 and a height, such as 1600x900" >&2
        exit 1
    }
    # QEMU rounds a width down to a multiple of 8, but the firmware doesn't, and the picture is then skewed.
    SIZE="$((BASH_REMATCH[1] / 8 * 8))x${BASH_REMATCH[2]}"
    # Two framebuffers have to fit, for page flipping.
    SCREEN_MEMORY="${SCREEN_MEMORY:-64}"
fi
[[ -n "${SCREEN_MEMORY:-}${SIZE:-}" ]] && screen=(-vga none -device "VGA${SCREEN_MEMORY:+,vgamem_mb=$SCREEN_MEMORY}${SIZE:+,xres=${SIZE%x*},yres=${SIZE#*x}}")
[[ -n "${DISK:-}" ]] && disk=(-drive "if=none,id=disk,format=raw,aio=$way,file=$DISK" -device virtio-blk-pci,drive=disk,disable-legacy=on)
[[ -n "${DISK2:-}" ]] && disk+=(-drive "if=none,id=disk2,format=raw,aio=$way,file=$DISK2" -device virtio-blk-pci,drive=disk2,disable-legacy=on)

display=(-display "${SCREEN:-none}")
# QEMU doesn't grab the keyboard for a click when there is a tablet, so Alt-F4 is for the window that QEMU is in. With X11, grab the
# keyboard while the pointer is over the window. With Wayland, GNOME asks about each grab, again and again. So QEMU only ignores
# requests to close its window there, and Ctrl-Alt-G grabs the keyboard.
if [[ "${SCREEN:-}" == gtk ]]; then
    [[ -n "${WAYLAND_DISPLAY:-}" && "${GDK_BACKEND:-}" != x11 ]] && display=(-display gtk,window-close=off) || display=(-display gtk,grab-on-hover=on)
fi
if [[ "${SCREEN:-}" == spice ]]; then
    qemu-system-x86_64 -display help | grep -x spice-app > /dev/null || { echo "run: QEMU can't use SPICE. On Debian or Ubuntu, install qemu-system-modules-spice" >&2; exit 1; }
    display=(-display none -spice "port=${SPICE_PORT:-5930},addr=127.0.0.1,disable-ticketing=on")
fi

# Send commands to QEMU itself through a pipe, to press keys and take screenshots.
serial=(-serial stdio -monitor none)
if [[ -n "${TYPE:-}" ]]; then
    rm -f "$out"/monitor.{in,out}; mkfifo "$out"/monitor.{in,out}
    # Keep the pipe open, so that writing to it doesn't wait for ever after QEMU has ended.
    exec 8<> "$out/monitor.in"
    serial=(-serial stdio -chardev "pipe,id=monitor,path=$out/monitor" -mon chardev=monitor)
fi
[[ "${KEYBOARD:-}" == 1 ]] && serial=(-serial mon:stdio)

kind="q35,accel=$accelerator"
# Leave out svm, because QEMU writes a warning about it on an Intel processor.
processor="${PROCESSOR:-qemu64,-svm,+rdrand,+smep,+umip}"
stopper=(-device isa-debug-exit,iobase=0x501,iosize=4)
if [[ "${PC:-}" == 1 ]]; then
    [[ -n "${TYPE:-}${SCREEN:-}" ]] || { echo "run: PC=1 needs TYPE or SCREEN" >&2; exit 1; }
    kind+=,pit=off
    processor+=,-hypervisor
    stopper=()
    serial=(-serial "$([[ "${PORT:-}" == 1 ]] && echo "file:$out/port" || echo none)" "${serial[@]:2}")
fi

if [[ "${NO_LINK:-}" == 1 ]]; then
    # Two of QEMU's igb cards can't be on the same bus.
    disk+=(-device pcie-root-port,id=port1,chassis=1 -device pcie-root-port,id=port2,chassis=2 -device "$NETWORK_CARD,id=unused,bus=port1,romfile=")
    NETWORK_CARD+=,bus=port2
    echo "set_link unused off" > "$out/monitor.in"
fi
[[ -n "${NETWORK:-}" ]] && disk+=(-netdev "$NETWORK,id=network" -device "${NETWORK_CARD:-virtio-net-pci,disable-legacy=on},netdev=network,romfile=")

# The controller interrupts in the way that real ones do (MSI). The machine has no other keyboard or mouse.
if [[ -n "${STICK:-}" ]]; then
    # With io_uring, QEMU 10.2.1 never answers a request to a USB stick.
    disk+=(-drive "if=none,id=stick,format=raw,aio=threads,file=$STICK")
    [[ "${USB:-}" == *drive=stick* ]] || USB="${USB:-} usb-storage,drive=stick,id=stick"
fi
tablet="${TABLET:-}"
[[ -z "$tablet" && -z "${USB:-}" && -n "${SCREEN:-}" && "$SCREEN" != none ]] && tablet=1
if [[ "$tablet" == 1 ]]; then
    disk+=(-device qemu-xhci,id=pointing,msix=off,msi=on -device usb-tablet,bus=pointing.0)

    if [[ -n "${TYPE:-}" ]]; then
        # The monitor can only move a mouse. QEMU's other protocol, QMP, can also place a tablet's pointer.
        rm -f "$out"/qmp.{in,out}; mkfifo "$out"/qmp.{in,out}
        exec 9<> "$out/qmp.in"
        disk+=(-chardev "pipe,id=qmp,path=$out/qmp" -mon chardev=qmp,mode=control)
        echo '{"execute": "qmp_capabilities"}' > "$out/qmp.in"
    fi
fi
if [[ -n "${USB:-}" ]]; then
    kind+=,i8042=off
    disk+=(-device "qemu-xhci,id=usb,msix=off,msi=on${USB_OPTIONS:+,$USB_OPTIONS}")
    for device in $USB; do disk+=(-device "$device,bus=usb.0"); done
fi

# The firmware loads the kernel from a virtio disk. From a disk on the machine's SATA controller, it can wait forever
# when the computer is busy. With disable-legacy=off, the disk has a different device number from the ones that
# programs use, so the kernel ignores it.
machine() {
    timeout --foreground --kill-after=5 "$1" qemu-system-x86_64 \
        -machine "$kind" -cpu "$processor" -smp "${PROCESSORS:-1}" -m "${MEMORY:-256}" "${display[@]}" -net none "${on_reset[@]}" \
        -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
        -drive if=pflash,format=raw,file="$out/vars.fd" \
        -drive if=none,id=boot,format=raw,file=fat:rw:"$out/esp" -device virtio-blk-pci,drive=boot,disable-legacy=off \
        ${NO_SCREEN:+-vga none} "${stopper[@]}" "${screen[@]}" "${disk[@]}" "${serial[@]}"
}

# take_screenshot <file>: saves a screenshot. The screen can still be changing after the text is on the serial port, and
# the small pictures in the dock change up to a second after their windows, so this waits until the screen has been the
# same for a second and a half.
take_screenshot() {
    local i since="${EPOCHREALTIME/./}"
    rm -f "$1.before"
    for ((i = 0; i < 50; i++)); do
        take_one_screenshot "$1" || return
        if cmp -s "$1" "$1.before"; then
            ((${EPOCHREALTIME/./} - since >= 1500000)) && break
        else
            since="${EPOCHREALTIME/./}"
        fi
        mv "$1" "$1.before"
        sleep 0.3
    done
    [[ -e "$1" ]] || mv "$1.before" "$1"
    rm -f "$1.before"
}

# read_log: prints the log that the kernel keeps in memory. The machine needs more than 8 GB of memory to have it.
read_log() {
    rm -f "$out/log.memory"
    echo "pmemsave 0x200000000 1048576 \"$out/log.memory\"" > "$out/monitor.in"
    until [[ "$(stat -c %s "$out/log.memory" 2>/dev/null)" == 1048576 ]]; do
        [[ -e "$out/typing" ]] || { echo "run: QEMU ended before it saved the log" >&2; return; }
        sleep 0.1
    done
    "$here/kept-log.sh" "$out/log.memory"
}

# take_one_screenshot <file>: saves one screenshot. The start of the file has its width and height, and there are three
# bytes for each pixel, so this can tell when the whole file is there.
take_one_screenshot() {
    local kind width height most i
    rm -f "$1"
    echo "screendump $1" > "$out/monitor.in"
    for ((i = 0; i < 100; i++)); do
        sleep 0.1
        [[ -s "$1" ]] || continue
        { read -r kind; read -r width height; read -r most; } < "$1"
        [[ "$(stat -c %s "$1")" == $((${#kind} + ${#width} + ${#height} + ${#most} + 4 + width * height * 3)) ]] && return
    done
    echo "run: no screenshot" >&2
    return 1
}

# press <key, move or button>...: sends keys and mouse actions to the machine.
press() {
    local key
    for key in "$@"; do
        case "$key" in
            move:*)   key="${key#*:}"; echo "mouse_move ${key%:*} ${key#*:}" ;;
            button:*) echo "mouse_button ${key#*:}" ;;
            wait:*)   sleep "${key#*:}"; continue ;;
            wheel:*)  echo "mouse_move 0 0 ${key#*:}" ;;
            place:*)  key="${key#*:}"
                      printf '{"execute": "input-send-event", "arguments": {"events": [%s, %s]}}\n' \
                          "{\"type\": \"abs\", \"data\": {\"axis\": \"x\", \"value\": ${key%:*}}}" \
                          "{\"type\": \"abs\", \"data\": {\"axis\": \"y\", \"value\": ${key#*:}}}" > "$out/qmp.in" ;;
            *)        echo "sendkey $key 20" ;;
        esac > "$out/monitor.in"
        sleep 0.1
    done
}

# wait_for_window <x> <y> <text>: waits until the text is in the terminal's window whose contents start there. The last screenshot
# is kept as waited.ppm, and if the text never comes, the text that is there instead is printed.
wait_for_window() {
    until { take_one_screenshot "$out/now.ppm" && cp "$out/now.ppm" "$out/waited.ppm" && "$here/fonts/read.sh" "$out/now.ppm" "$1" "$2"; } 2> /dev/null | grep -qF -- "$3"; do
        if [[ ! -e "$out/typing" ]]; then
            echo "run: QEMU ended before the window at $1,$2 had '$3'. The last screenshot is $out/waited.ppm. The text there is:" >&2
            "$here/fonts/read.sh" "$out/waited.ppm" "$1" "$2" 2> /dev/null | grep '[^ ?]' >&2
            return 1
        fi
        sleep 0.3
    done
}

# type_from <file>: types each text in the file, once the text that it waits for is on the serial port. It only looks
# after the place where it found the last one.
type_from() {
    local line wait text at=0 found
    while IFS= read -r line; do
        wait="${line%%=>*}"; text="${line#*=>}"
        found=0
        if [[ "$wait" =~ ^@([0-9]+),([0-9]+):(.*)$ ]]; then
            wait_for_window "${BASH_REMATCH[@]:1}" || return
            wait=
        fi
        # For as long as the machine runs, because what it does first can take minutes.
        if [[ "$wait" == any:* ]]; then
            until LC_ALL=C grep -aqF -- "${wait#any:}" "$out/serial"; do
                [[ -e "$out/typing" ]] || return
                sleep 0.1
            done
            wait=
        fi
        [[ -n "$wait" ]] && while true; do
            found="$(tail -c +$((at + 1)) "$out/serial" | LC_ALL=C grep -abo -F -m1 -- "$wait" | head -1)"
            [[ -n "$found" ]] && break
            [[ -e "$out/typing" ]] || return
            sleep 0.1
        done
        at=$((at + ${found%%:*} + ${#wait}))
        if [[ "$text" == ![a-z]* ]]; then echo "${text#!}" > "$out/monitor.in"; elif [[ "$text" == "@ "* ]]; then press ${text#@ }; elif [[ "$text" == @* ]]; then take_screenshot "$out/${text#@}.ppm"; else printf "$text"; fi
    done < "$1"

    # Keep the input open until the machine stops, because a program could do something when its input ends.
    while [[ -e "$out/typing" ]]; do sleep 0.1; done
}

# read_screen: prints the text on the screen. It also keeps that in screen-now, and the text that was there before it changed in
# screen-before. When the kernel stops, its own text replaces what the processes wrote, which could have the reason.
read_screen() {
    { take_one_screenshot "$out/now.ppm" && "$here/fonts/read.sh" "$out/now.ppm"; } > "$out/screen-read" 2> /dev/null || return
    if ! cmp -s "$out/screen-read" "$out/screen-now"; then
        mv "$out/screen-now" "$out/screen-before"
        mv "$out/screen-read" "$out/screen-now"
        [[ ! -e "$out/screen-now.ppm" ]] || mv "$out/screen-now.ppm" "$out/screen-before.ppm"
        cp "$out/now.ppm" "$out/screen-now.ppm"
    fi
    cat "$out/screen-now"
}

# act_on_screen <file>: does what each line of the file says, once the text that it waits for is on the screen. Then it
# stops the machine.
act_on_screen() {
    local line wait text
    : > "$out/screen-now"; : > "$out/screen-before"
    while IFS= read -r line; do
        wait="${line%%=>*}"; text="${line#*=>}"
        while [[ -n "$wait" ]] && ! read_screen | grep -qF -- "$wait"; do
            [[ -e "$out/typing" ]] || { echo "run: QEMU ended before the screen had '$wait'. The last screens were:" >&2; cat "$out"/screen-{before,now} >&2; return; }
            sleep 0.3
        done
        if [[ "$text" == "@ "* ]]; then
            press ${text#@ }
        elif [[ "$text" == ![a-z]* ]]; then
            echo "${text#!}" > "$out/monitor.in"
        elif [[ "$text" == "log" ]]; then
            read_log
        elif [[ "$text" == "restart" ]]; then
            # QEMU ends when the machine restarts.
            while [[ -e "$out/typing" ]]; do sleep 0.1; done
            echo "restarted"
            return
        elif [[ "$text" == @* ]]; then
            take_screenshot "$out/${text#@}.ppm"
            "$here/fonts/read.sh" "$out/${text#@}.ppm"
        fi
    done < "$1"
    echo quit > "$out/monitor.in"
}

# watch_time: if the machine is still running 5 seconds before its time limit, writes what it is doing to `stuck`: some of
# the processor's registers, three times, and the last output. HLT=1 means that the processor is waiting.
watch_time() {
    local end=$((SECONDS + ${TIMEOUT:-20} - 5)) i
    while ((SECONDS < end)); do
        [[ -e "$out/typing" ]] || return
        sleep 0.5
    done
    for i in 1 2 3; do
        echo "info registers" > "$out/monitor.in"
        sleep 1
    done
    {
        echo "run: the registers, three times:"
        tr -d '\r' < "$out/monitor.log" | grep -aE '^(RIP=|RSI=|CS =|CR0=)' | tail -12
        echo "run: the last output:"
        tail -c 1000 "$out/serial" | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'
    } > "$out/stuck"
}

if [[ -n "${TYPE:-}" ]]; then
    rm -f "$out/stuck" "$out/waited.ppm"
    : > "$out/typing"; : > "$out/serial"
    # QEMU stops if nothing reads what its monitor prints, which is a lot after many screenshots.
    cat "$out/monitor.out" > "$out/monitor.log" &
    reader=$!
    watch_time &
fi

if [[ "${PC:-}" == 1 && -n "${TYPE:-}" ]]; then
    { machine "${TIMEOUT:-20}" < /dev/null > "$out/qemu.log" 2>&1; echo $? > "$out/status"; rm "$out/typing"; } &
    act_on_screen "$TYPE" | OUT="$out" "$here/where.sh"
    wait
    # QEMU ends with 0 when it is told to stop, and the lines below expect 1 for that.
    status=$(( $(< "$out/status") == 0 ? 1 : 124 ))
elif [[ "${KEYBOARD:-}" == 1 || ( -n "${SCREEN:-}" && -z "${TYPE:-}" ) ]]; then
    machine 0
    status=$?
elif [[ -n "${TYPE:-}" ]]; then
    type_from "$TYPE" | { machine "${TIMEOUT:-20}"; status=$?; rm "$out/typing"; exit $status; } | tee "$out/serial" | OUT="$out" "$here/where.sh"
    status=${PIPESTATUS[1]}
    # The pipe never opens if QEMU couldn't start.
    kill "$reader" 2> /dev/null
    wait
else
    machine "${TIMEOUT:-20}" < /dev/null | OUT="$out" "$here/where.sh"
    status=${PIPESTATUS[0]}
fi

case $status in
    1)   exit 0 ;;
    124)
        echo "run: the kernel didn't stop in time" >&2
        [[ -s "$out/stuck" ]] && cat "$out/stuck" >&2
        exit 124 ;;
    *)   echo "run: the kernel stopped with status $(( (status - 1) / 2 ))" >&2; exit 1 ;;
esac
