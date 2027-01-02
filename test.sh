#!/usr/bin/env bash
# Runs the tests. Most of them build the kernel, boot it in QEMU and check what it writes to the serial port. It runs
# four tests at a time. Set JOBS to change that.
#
# To run only some tests, give their names as arguments:
# - projects: every ghul-project.json compiles, and names the sources in its folder
# - hello: the kernel writes a line and stops normally
# - older-processor: the kernel runs on a processor without SMEP and UMIP, and says that it doesn't have them
# - tests/works/: each tests a feature of ghūl in the kernel
# - tests/stops/: each causes a fault that stops the kernel. The report must have each `// expect:` line. A * in those
#   lines matches anything
# - tests/programs/: each runs a program, with any assembly beside it. The output must have each `// expect:` line,
#   and the kernel must go on running afterwards
# - program-: a test from tests/works/, run in a program instead of the kernel
# - processors-1 to processors-4: the kernel starts the other processors of a machine with that many, and works without one
#   that doesn't start
# - multiprocessor: processes run on all the processors, and some are stopped while they run on another one
# - smp-: a test with 2, 3, 4 or 8 processors that all run processes, or with 4 of which one in each core does (smp-cores-)
# - several: several programs run at once, each with its own registers and memory
# - fairness: the scheduler gives processes equal shares of the processors, and those that have children one share with them. It runs those
#   that waited soon after they are ready
# - messages: programs call each other, and some of them do it wrongly
# - console: programs write and read through the console service. One of them was built with different versions of its
#   types
# - volume: the format of the files on a disk, on Linux
# - examples: what the programs in examples/ draw, on Linux
# - bigint: arithmetic with large whole numbers, on Linux
# - memory: how the kernel reads the firmware's map of the memory, on Linux
# - fonts: the fonts for the screen, on Linux
# - files: the disk and file services. The machine starts twice with the same disk, which is then checked on Linux
# - starts: programs start others from a file
# - reserves: the memory of programs is charged to the ones that started them, and can be reserved
# - intel-screen: how the kernel changes the size of the screen, with a simulated graphics card. This runs on Linux
# - shares: programs share memory, and what happens to it when each one ends
# - fuzz: processes make system calls with random arguments, which others change meanwhile. The kernel has to keep running, and a process that
#   only checks its own memory mustn't find an error. FUZZ_SEED and FUZZ_SECONDS set the seed of the random numbers and how long it runs, and
#   TIMEOUT has to be longer than that: FUZZ_SEED=7 FUZZ_SECONDS=600 TIMEOUT=700 ./test.sh smp-4-fuzz
# - pieces: a program gets a block of memory in several pieces, if no free run is long enough
# - slices: a process stops at its CPU time limit, even if interrupts used up a time slice before it ran
# - assigns: a process assigns the serial port and a disk to its children
# - network: a process sends messages to a program on this computer through a virtio-net NIC, and compares the answers
# - network-frames: the same, but the program is a whole computer, which also sends many corrupted frames
# - network-intel, network-intel-frames: the same two with an Intel 82576, after another one that has no link
# - network-protocols: the ARP, IPv4 and UDP stack on its own, on Linux
# - requests: the request protocol over a simulated network that loses packets, on Linux
# - proxy: a process sends requests to the proxy, which runs on this computer
# - proxy-stick: the same on a machine like a PC, with an Intel 82576 and the network's settings on a USB stick. It also starts without
#   the settings and with wrong ones
# - recorder: a process records the screen, and a program on this computer saves it. Screenshots have to be the same as a frame of it
# - screen-stream: the encoding of those recordings, on Linux
# - remote: the protocol for showing programs that run on a Linux computer, over a simulated network that loses packets, on Linux
# - proxy-services: the proxy forwards requests to a simulated HTTP service, on Linux
# - shell: the system starts the shell, which runs a tool, and reports what went wrong with others
# - shell-source: how the shell reads what you type and finds it again in a window of another size, which analyser each project gets, and
#   which window opens in front, on Linux
# - image: a program reads the executables in the kernel's image
# - modules: a program loads others into itself. They share its types, values and exceptions
# - screen: processes assign the screen to each other and draw on it. A screenshot is compared with the right one
# - wide-screen: the same as screen, with the size of a laptop's screen, 2256 by 1504 pixels, which the kernel keeps in a virtual machine
# - shown: the console on the screen. Screenshots are compared with the checksums of ones that were right
# - windows: a program with ghul-gui's widgets in a window
# - two-windows: moves, covers and closes the windows of a program that has two
# - groups: a program opens windows without a frame in a group, and moves, minimizes and closes them
# - shapes: a program's windows are a ring and a disc, and get only the clicks in them
# - large-screen: the same as two-windows, on a screen of 3840 by 2160 pixels, where text, windows and the pointer are larger
# - resizes: windows get another size, and ones that are as sharp as the screen, on a screen of 3840 by 2160 pixels
# - pictures: pictures among the text on the console
# - system: the whole system. The kernel starts only the first program
# - saved: the files on a second disk, after the machine is turned off while a program writes them
# - fat: finding a file on images of USB sticks. This runs on Linux
# - stick: the same as saved, with a file on a USB stick, which is also behind a hub and unplugged. Nothing else on the stick
#   changes
# - pc: the whole system on a machine with no serial port and no virtio disk. The disk is in the kernel's image
# - hangs: a kernel that never ends stops at its time limit, and then restarts the machine
# - keys: a kernel shows the codes of the keys that are pressed, to try a real keyboard with
# - pc-fault: on a machine like that, the kernel shows a report of a fault on the screen, keeps it in memory and restarts
# - pc-restarts: on a machine without a serial port, the reason why the system stopped stays on the screen
# - log: a program reads the log that the kernel keeps in memory, and after a reset the log of the previous start
# - library: a program uses files through the runtime library, as it does on Linux. Its output must be the same as
#   there
# - calls: a program starts a service from the disk and calls it
# - links: ghul-link runs on the system and links a program, which is then started
# - without-llvm-: a test of a program that the compiler builds with its own code generator, without LLVM
# - damaged: the kernel is given executables with damaged headers. It has to refuse them, or load them safely
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export here

# put_linker <directory> <disk>: builds ghul-link as a program for the system, and the object files of the program
# hello for it to link. Puts them on the disk.
put_linker() (
    set -e
    source "$here/tools.sh"
    link="$(cd "$(dirname "$GHUL_LINK")/../../.." && pwd)"

    RTTI=1 build_program "$1/link" "$link"/{src,command}/*.ghul "$here"/library/*.{ghul,s} "$here/services/files/files.ghul"
    build_program "$1/hello" "$here/tests/programs/hello"
    mkdir -p "$1/parts"
    cp "$1"/hello/*.o "$1/parts"
    # Build ghul-link for Linux from the same source too, because $GHUL_LINK might be older.
    build_linux "$1/linux/ghul-link" "$link"/{src,command}/*.ghul
    "$1/linux/ghul-link" --base 0x8000000000 -o "$1/same" "$1"/parts/*.o
    "$here/files/image.sh" "$2" put link "$1/link/program.elf"
    "$here/files/image.sh" "$2" put parts "$1/parts"
    "$here/files/image.sh" "$2" put steps-program "$1/program/program.elf"
    "$here/files/image.sh" "$2" put start "$here/tests/links/start"
    "$here/files/image.sh" "$2" put steps "$here/tests/links/steps"
)
export -f put_linker

# put_counter <directory> <disk>: puts the service on the disk, and the program that calls it. The system starts that
# program.
put_counter() (
    set -e
    source "$here/tools.sh"
    RTTI=1 build_program "$1/counter" "$here/tests/calls/counter"
    echo asker > "$1/start"
    "$here/files/image.sh" "$2" put start "$1/start"
    "$here/files/image.sh" "$2" put asker "$1/program/program.elf"
    "$here/files/image.sh" "$2" put counter "$1/counter/program.elf"
)
export -f put_counter

# put_system <directory> <disk> <folder>: makes a disk with the program in that folder of tests, for the system to start.
put_system() (
    set -e
    source "$here/tools.sh"
    RTTI=1 build_program "$1/started" "$here/tests/$3"
    "$here/files/image.sh" "$2" make 1024
    "$here/files/image.sh" "$2" put program "$1/started/program.elf"
    "$here/files/image.sh" "$2" put start "$here/tests/$3/start"
)
export -f put_system

# check_stick <directory>: checks the file on a stick for damage, and that nothing else on the stick has changed.
check_stick() (
    set -e
    OUT="$1/tool" "$here/services/usb/test.sh" get "$1/stick.img" "$1/after.img"
    "$here/files/image.sh" "$1/after.img" check
    cp "$1/stick.img" "$1/restored.img"
    OUT="$1/tool" "$here/services/usb/test.sh" put "$1/restored.img" "$1/before.img"
    cmp "$1/restored.img" "$1/new-stick.img"
)
export -f check_stick

# put_crashes <directory> <disk> <test>: puts the session manager on the disk, and the program that takes the place of the shell and of the
# monitor. For the test `crashes-alone`, the program doesn't open the monitor.
put_crashes() (
    set -e
    source "$here/tools.sh"
    RTTI=1 build_program "$1/session-manager" "$here/session-manager"
    mkdir -p "$1/system"
    cp "$1/session-manager/program.elf" "$1/system/session-manager"
    cp "$1/program/program.elf" "$1/system/monitor"
    "$here/files/image.sh" "$2" put shell "$1/program/program.elf"
    "$here/files/image.sh" "$2" put system "$1/system"
    "$here/files/image.sh" "$2" put start "$here/tests/crashes/start"
    [[ "$3" != crashes-alone ]] || "$here/files/image.sh" "$2" put opens-nothing "$here/tests/crashes/start"
)
export -f put_crashes

# start_peer <directory> <messages or frames>: builds and starts the program on this computer that tests/network sends
# messages to. Its process ID is then in `peer`, and `connected` says what to connect the network card to.
start_peer() {
    local port
    (set -e; source "$here/tools.sh"; build_linux "$1/peer" "$here/tests/network/peer") > "$1/peer.log" 2>&1 || return 1
    rm -f "$1/port"
    "$1/peer" "$2" > "$1/port" 2>> "$1/peer.log" &
    peer=$!
    until [[ -s "$1/port" ]]; do
        kill -0 "$peer" 2> /dev/null || return 1
        sleep 0.1
    done
    port="$(< "$1/port")"
    connected=user
    [[ "$2" == frames ]] && connected="dgram,local.type=inet,local.host=127.0.0.1,local.port=0,remote.type=inet,remote.host=127.0.0.1,remote.port=$port"
    printf '%s: which port?=>%s\\r\n' first "$port" second "$port" > "$1/typed"
}
export -f start_peer

# start_receiver <directory>: builds and starts the program on this computer that saves recordings of the screen. It is like start_peer, and it
# writes the network's settings.
start_receiver() {
    OUT="$1" "$here/screen-stream/receiver/build.sh" > "$1/receiver.log" 2>&1 || return 1
    rm -f "$1/port"
    "$1/ghul-os-screen-receiver" receive 127.0.0.1:0 "$1/stream" 5 > "$1/port" 2>> "$1/receiver.log" &
    peer=$!
    until [[ -s "$1/port" ]]; do
        kill -0 "$peer" 2> /dev/null || return 1
        sleep 0.1
    done
    connected=user
    printf 'address 10.0.2.15/24\ngateway 10.0.2.2\nproxy 10.0.2.2:4680\nscreen-receiver 10.0.2.2:%s\n' "$(sed 's/^port //' "$1/port")" > "$1/network.txt"
}
export -f start_receiver

# check_recording <directory>: checks that screenshots are in the recording.
check_recording() {
    local picture
    "$1/ghul-os-screen-receiver" about "$1/stream" | tee "$1/about"
    for picture in first-2 without-2; do
        "$1/ghul-os-screen-receiver" find "$1/stream" "$1/$picture.ppm" || { echo "$picture isn't in the recording"; return 1; }
    done
    grep -q ' 0 missing, 0 not complete' "$1/about" || return 1
    grep -q 'resent = [1-9]' "$1/serial" || { echo "no packets were sent again"; return 1; }
    # Two pictures for each second, each of which has 4 bytes for each pixel.
    (( $("$1/ghul-os-screen-receiver" video "$1/stream" 2 | wc -c) % (1280 * 800 * 4) == 0 )) || { echo "the video isn't whole pictures"; return 1; }
}
export -f check_recording

# take_apart <directory>: runs the tests of the shell's source that can run on Linux.
take_apart() (
    set -e
    source "$here/tools.sh"
    build_linux "$1/manifests" "$here/tests/shell/manifests"
    build_linux "$1/statements" "$here/tests/shell/statements"
    build_linux "$1/drawn" "$here/tests/shell/drawn"
    build_linux "$1/pool" "$here/tests/shell/pool"
    build_linux "$1/tools" "$here/tests/shell/tools"
    build_linux "$1/window-order" "$here/tests/shell/window-order"
    "$1/manifests" && "$1/statements" && "$1/drawn" && "$1/pool" && "$1/tools" && "$1/window-order"
)
export -f take_apart

# draw_quarters <width>x<height> [second]: writes what tests/screen should draw first, or the second one, which has the quarters in
# the opposite order.
draw_quarters() {
    local row width="${1%x*}" height="${1#*x}"
    printf 'P6\n%s %s\n255\n' "$width" "$height"
    row() { printf "$1%.0s" $(seq "$((width / 2))"); printf "$2%.0s" $(seq "$((width / 2))"); }
    local colors=('\xff\0\0' '\0\xff\0' '\0\0\xff' '\x10\x20\x30')
    [[ "${2:-}" == second ]] && colors=("${colors[3]}" "${colors[2]}" "${colors[1]}" "${colors[0]}")
    for ((row = 0; row < height / 2; row++)); do row "${colors[0]}" "${colors[1]}"; done
    for ((row = 0; row < height / 2; row++)); do row "${colors[2]}" "${colors[3]}"; done
}
export -f draw_quarters

# put_dev_box <out>: makes the files that the file server has.
put_dev_box() {
    rm -rf "${1:?}/served"
    mkdir -p "$1/served/directory"
    echo "hello from Linux" > "$1/served/hello.txt"
    echo "at first" > "$1/served/changes.txt"
    echo old > "$1/served/directory/old.txt"
    { head -c 199992 /dev/zero | tr '\0' x; echo "the end"; } > "$1/served/directory/long.txt"
}
export -f put_dev_box

# check_dev_box <out>: checks the files after the program has changed them.
check_dev_box() {
    diff <(printf '%s\n' changes.txt directory directory/long.txt hello.txt later.txt "long copy.txt" made made/moved.txt) <(cd "$1/served" && find . -mindepth 1 | sed 's/^..//' | LC_ALL=C sort) &&
        diff <(printf 'at first\nfrom this computer\n') "$1/served/changes.txt" && diff <(echo later) "$1/served/later.txt" &&
        diff <(printf 'one\ntwo\n') "$1/served/made/moved.txt" && cmp "$1/served/directory/long.txt" "$1/served/long copy.txt"
}
export -f check_dev_box

check() {
    local name="$1" out="$here/out/tests/$1" file settings=() expected=() serial status want=0 line run= rtti= services= type= disk= disk2= in_kernel= pc= usb= tablet= usb_options= stick= restart=60 limit=0 memory= processors= no_screen= size= first_size= modules= port= port_is_used=0 peer= connected= network_card= resets= processor=

    # These tests run on Linux.
    if [[ "$name" == format || "$name" == volume || "$name" == bigint || "$name" == fonts || "$name" == examples || "$name" == memory || "$name" == fat || "$name" == intel-screen || "$name" == network-protocols || "$name" == requests || "$name" == proxy-services || "$name" == screen-stream || "$name" == remote || "$name" == file-server || "$name" == mount ]]; then
        mkdir -p "$out"
        if ! OUT="$out" "$here/$(sed 's/^volume$/files/; s/^memory$/src/; s/^fat$/services\/usb/; s/^intel-screen$/machine\/x86-64/; s/^network-protocols$/network/; s/^proxy-services$/proxy/; s/^mount$/services\/mount/' <<< "$name")/test.sh" > "$out/log" 2>&1; then
            echo "failed: $name:"; tail -20 "$out/log"
            return 1
        fi
        echo "passed: $name"
        return
    fi

    if [[ "$name" == projects ]]; then
        mkdir -p "$out"
        if ! "$here/projects.sh" > "$out/log" 2>&1; then
            echo "failed: $name:"; tail -20 "$out/log"
            return 1
        fi
        echo "passed: $name"
        return
    fi

    if [[ "$name" == shell-source ]]; then
        mkdir -p "$out"
        if ! take_apart "$out" > "$out/log" 2>&1; then
            echo "failed: $name:"; tail -20 "$out/log"
            return 1
        fi
        echo "passed: $name"
        return
    fi

    local WITHOUT_LLVM= SMP=
    if [[ "$name" == smp-* ]]; then
        name="${name#smp-}"
        export SMP=all
        case "$name" in
            2-*) processors=2,cores=1,threads=2 ;;
            3-*) processors=3,cores=3,threads=1 ;;
            4-*) processors=4,cores=2,threads=2 ;;
            8-*) processors=8,cores=4,threads=2 ;;
            cores-*) processors=4,cores=2,threads=2; SMP=cores ;;
        esac
        name="${name#*-}"
    fi
    [[ "$name" == without-llvm-* ]] && { export WITHOUT_LLVM=1; name="${name#without-llvm-}"; }

    case "$name" in
        older-processor) file="$here/tests/kernels/hello"; processor="qemu64,-svm,+rdrand"; expected=("starting: the processor doesn't have SMEP or UMIP" 'hello from ghūl') ;;
        hello)   file="$here/tests/kernels/hello"; expected=('hello from ghūl') ;;
        works/*) file="$here/tests/$name"; expected=('probe: works') ;;
        programs/*) file="$here/tests/kernels/program"; run="$here/tests/$name"
                 mapfile -t expected < <(sed -n 's|^// expect: ||p' "$here/tests/$name"/*.ghul)
                 [[ ${#expected[@]} != 0 ]] && expected+=('kernel: has all its memory' 'kernel: works') ;;
        damaged) file="$here/tests/kernels/damaged"; run="$here/tests/programs/hello"
                 expected=('loaded *' 'kernel: has all its memory' 'kernel: works') ;;
        processors-*) file="$here/tests/kernels/processors"; run="$here/tests/programs/hello"
                 local count="${name#processors-}" cores=$(( (${name#processors-} + 1) / 2 )) i
                 processors="$count"; ((count % 2 == 0)) && processors="$count,cores=$cores,threads=2"
                 ((count == 3)) && processors=3,maxcpus=4,cores=2,threads=2
                 expected=("starting: found $count processor*, in $cores core*" "starting: processor $count (number 200, core *) didn't start"
                     "kernel: $((count - 1)) have halted" 'hello from a program' 'kernel: works')
                 for ((i = 1; i < count; i++)); do expected+=("starting: processor $i (number $i, core $((i / 2))) started after * µs, and halted"); done ;;
        multiprocessor) file="$here/tests/kernels/multiprocessor"; run="$here/tests/multiprocessor"
                 expected=('kernel: ran at the same time: true' 'kernel: 9 processes checked their results, and 0 failed' 'kernel: terminated 200 processes'
                     'kernel: rolled back 100 times' 'kernel: rolled back while it committed: true' 'kernel: had the lock while memory was cleared: true' 'kernel: stopped 100 processes while memory was cleared'
                     'kernel: stopped 40 processes while their pages were restored: true'
                     'kernel: a process answered 100 calls and rolled back after each: true' 'kernel: a process rolled back when it ran out of memory: true' 'kernel: found out that 500 processes exited' 'kernel: every processor ran: true' 'kernel: idle at most as long as it ran: true'
                     'kernel: has all its memory' 'kernel: works') ;;
        several) file="$here/tests/kernels/several"; run="$here/tests/several"
                 expected=('1: 0 registers changed' '2: 0 registers changed' '3: 0 registers changed'
                     '1: kept 399800' '2: kept 399800' '1: had 1? MB' '1: slept 4' '  writing 0x100000'
                     'process terminated: it used more CPU time than its limit'
                     "ended: 1, 2, 3, 1, 2, terminated, 1, terminated, 1, refused: there isn't enough memory"
                     'took time slices in turn: true' 'terminated in time: true' 'ran for a while'
                     'kernel: has all its memory' 'kernel: works') ;;
        fairness) file="$here/tests/kernels/fairness"; run="$here/tests/fairness"; memory=768
                 expected=('kernel: 1 process more than processors, and equal shares: true' "kernel: short processes, one after another, don't get more: true"
                     "kernel: a process that waited for long doesn't get more: true" 'kernel: a process that sleeps runs soon after it wakes: true'
                     'kernel: 100 processes, and equal shares: true' "kernel: a process that draws isn't slowed by 50 children of another: true"
                     "kernel: 10 children together don't get more than one process: true" "kernel: time that nobody else wanted isn't held against a process: true"
                     'kernel: works') ;;
        messages) file="$here/tests/kernels/messages"; run="$here/tests/messages"
                 mapfile -t expected < "$here/tests/messages/expected" ;;
        console) file="$here/tests/kernels/console"; rtti=1; services=console; type="$here/tests/console/typed"
                 run="$here/tests/console"
                 mapfile -t expected < "$here/tests/console/expected"
                 # Expect every line of both programs, without another line in the middle.
                 for ((i = 0; i < 200; i++)); do
                     expected+=("a$i aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa." "b$i bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.")
                 done ;;
        files)   file="$here/tests/kernels/files"; rtti=1; services="disk files"; disk="$out/disk.img"
                 run="$here/tests/files"
                 mapfile -t expected < "$here/tests/files/expected" ;;
        starts)  file="$here/tests/kernels/starts"; rtti=1; services="console disk files"; disk="$out/disk.img"
                 run="$here/tests/starts"
                 mapfile -t expected < "$here/tests/starts/expected" ;;
        reserves) file="$here/tests/kernels/starts"; rtti=1; services="console disk files"; disk="$out/disk.img"
                 run="$here/tests/reserves"
                 mapfile -t expected < "$here/tests/reserves/expected" ;;
        assigns) file="$here/tests/kernels/assigns"; rtti=1; services="console disk files"; disk="$out/disk.img"; type="$here/tests/assigns/typed"
                 run="$here/tests/assigns"
                 mapfile -t expected < "$here/tests/assigns/expected" ;;
        network|network-frames|network-intel|network-intel-frames) file="$here/tests/kernels/network"; rtti=1; services=network; type="$out/typed"
                 run="$here/tests/network"
                 [[ "$name" == *intel* ]] && network_card=igb
                 mapfile -t expected < "$here/tests/network/expected" ;;
        proxy)   file="$here/src"; rtti=1; services="first display console disk files network"; disk="$out/disk.img"; memory=512
                 run="$here/tests/proxy"
                 mapfile -t expected < "$here/tests/proxy/expected" ;;
        dev-box) file="$here/src"; rtti=1; services="first display console disk files network mount"; disk="$out/disk.img"; memory=768
                 run="$here/tests/dev-box"
                 mapfile -t expected < "$here/tests/dev-box/expected" ;;
        recorder) file="$here/src"; rtti=1; services="first display console disk files network recorder"; disk="$out/disk.img"; memory=512
                 run="$here/tests/recorder"; type="$here/tests/recorder/typed"
                 mapfile -t expected < "$here/tests/recorder/expected" ;;
        proxy-stick) file="$here/src"; rtti=1; services="first display console disk files usb network"; in_kernel="$out/disk.img"; stick="$out/stick.img"; memory=512
                 network_card=igb; type="$here/tests/proxy/typed-stick"
                 mapfile -t expected < <(cat "$here/tests/proxy/expected" "$here/tests/proxy/expected-stick") ;;
        image)   file="$here/tests/kernels/image"; run="$here/tests/image"
                 mapfile -t expected < "$here/tests/image/expected" ;;
        screen)  file="$here/tests/kernels/screen"; run="$here/tests/screen"; type="$here/tests/screen/typed"
                 mapfile -t expected < "$here/tests/screen/expected" ;;
        wide-screen) file="$here/tests/kernels/screen"; run="$here/tests/screen"; type="$here/tests/screen/typed"; first_size=2256x1504
                 mapfile -t expected < <(sed '1s/1280x800/2256x1504/' "$here/tests/screen/expected") ;;
        shares)  file="$here/tests/kernels/shares"; run="$here/tests/shares"
                 mapfile -t expected < "$here/tests/shares/expected" ;;
        arguments) file="$here/tests/kernels/arguments"; run="$here/tests/arguments"
                 mapfile -t expected < "$here/tests/arguments/expected" ;;
        fuzz)    file="$out/kernels/fuzz"; run="$here/tests/fuzz"; disk="$out/disk.img"; memory=768
                 # This is a copy, so that the seed can be different. It has the sources of the other kernels for tests.
                 mkdir -p "$file"; cp "$here"/tests/kernels/fuzz/* "$file"
                 sed 's|\.\./\.\./\.\./|../../../../../|g' "$here/tests/kernels/ghul-project.json" > "$out/kernels/ghul-project.json"
                 sed -i "s/SEED: word => .*/SEED: word => ${FUZZ_SEED:-1}w/; s/SECONDS: word => .*/SECONDS: word => ${FUZZ_SECONDS:-10}w/" "$file/settings.ghul"
                 mapfile -t expected < "$here/tests/fuzz/expected" ;;
        addresses)  file="$here/tests/kernels/addresses"; run="$here/tests/addresses"
                 mapfile -t expected < "$here/tests/addresses/expected" ;;
        undone)  file="$here/tests/kernels/undone"; run="$here/tests/undone"
                 mapfile -t expected < "$here/tests/undone/expected" ;;
        processes) file="$here/tests/kernels/processes"; run="$here/tests/processes"
                 mapfile -t expected < "$here/tests/processes/expected" ;;
        pieces)  file="$here/tests/kernels/pieces"; run="$here/tests/pieces"; memory=256
                 expected=('has 20 MB: true, cleared: true' 'each page is its own: true' 'freed: true, and only once: true' 'rolled back: true'
                     "a part can't be freed: true" 'freed again: true' '80 MB is refused: true' 'has 20 MB again: true, cleared: true'
                     'kernel: has all its memory: true' 'kernel: works') ;;
        slices)  file="$here/tests/kernels/slices"; run="$here/tests/slices"
                 expected=('kernel: the process is waiting' 'process terminated: it used more CPU time than its limit' 'kernel: works') ;;
        shown)   file="$here/tests/kernels/shown"; rtti=1; services="display console"; run="$here/tests/shown"; type="$here/tests/shown/typed"
                 mapfile -t expected < "$here/tests/shown/expected" ;;
        windows) file="$here/tests/kernels/shown"; rtti=1; services="display console"; run="$here/tests/windows"; type="$here/tests/windows/typed"
                 mapfile -t expected < "$here/tests/windows/expected" ;;
        two-windows) file="$here/tests/kernels/shown"; rtti=1; services="display console"; run="$here/tests/two-windows"; type="$here/tests/two-windows/typed"
                 mapfile -t expected < "$here/tests/two-windows/expected" ;;
        groups) file="$here/tests/kernels/shown"; rtti=1; services="display console"; run="$here/tests/groups"; type="$here/tests/groups/typed"
                 mapfile -t expected < "$here/tests/groups/expected" ;;
        shapes) file="$here/tests/kernels/shown"; rtti=1; services="display console"; run="$here/tests/shapes"; type="$here/tests/shapes/typed"
                 mapfile -t expected < "$here/tests/shapes/expected" ;;
        large-screen) file="$here/tests/kernels/shown"; rtti=1; services="display console"; run="$here/tests/two-windows"; type="$here/tests/large-screen/typed"
                 size=3840x2160; memory=512
                 mapfile -t expected < "$here/tests/two-windows/expected" ;;
        resizes) file="$here/tests/kernels/shown"; rtti=1; services="display console"; run="$here/tests/resizes"; type="$here/tests/resizes/typed"
                 size=3840x2160; memory=512
                 mapfile -t expected < "$here/tests/resizes/expected" ;;
        pictures) file="$here/tests/kernels/shown"; rtti=1; services="display console"; run="$here/tests/pictures"; type="$here/tests/pictures/typed"
                 mapfile -t expected < "$here/tests/pictures/expected" ;;
        modules) file="$here/tests/kernels/modules"; run="$here/tests/modules/program.ghul"
                 modules="$(printf "$here/tests/modules/lines/%s.ghul " defines uses throws counts counts-more counts-again)"
                 mapfile -t expected < "$here/tests/modules/expected" ;;
        system)  file="$here/src"; rtti=1; services="first display console disk files"; disk="$out/disk.img"; type="$here/tests/system/typed"
                 run="$here/tests/system"
                 mapfile -t expected < "$here/tests/system/expected" ;;
        saved)   file="$here/src"; rtti=1; services="first display console disk files"; disk="$out/disk.img"; disk2="$out/disk2.img"
                 run="$here/tests/saved"
                 mapfile -t expected < "$here/tests/saved/expected" ;;
        stick)   file="$here/src"; rtti=1; services="first display console disk files usb"; in_kernel="$out/disk.img"; stick="$out/stick.img"
                 type="$out/typed-unplug"; usb_options=p3=0
                 mapfile -t expected < "$here/tests/saved/expected-stick" ;;
        library) file="$here/tests/kernels/starts"; rtti=1; services="console disk files"; disk="$out/disk.img"
                 run="$here/tests/library"
                 mapfile -t expected < "$here/tests/library/expected" ;;
        crashes) file="$here/src"; rtti=1; services="first display console disk files"; disk="$out/disk.img"; type="$here/tests/crashes/typed"; memory=512
                 run="$here/tests/crashes"
                 mapfile -t expected < "$here/tests/crashes/expected" ;;
        crashes-alone) file="$here/src"; rtti=1; services="first display console disk files"; disk="$out/disk.img"; memory=512
                 run="$here/tests/crashes"
                 mapfile -t expected < "$here/tests/crashes/expected-alone" ;;
        restarts) file="$here/src"; rtti=1; services="first display console disk files"; disk="$out/disk.img"
                 run="$here/tests/restarts"
                 mapfile -t expected < "$here/tests/restarts/expected" ;;
        pc-restarts) file="$here/src"; rtti=1; services="first display console disk files"; in_kernel="$out/disk.img"; pc=1; type="$here/tests/restarts/typed-pc"
                 mapfile -t expected < "$here/tests/restarts/expected-pc" ;;
        log)     file="$here/src"; rtti=1; services="first display console disk files"; disk="$out/disk.img"; memory=9216; resets=1
                 run="$here/tests/log"; type="$here/tests/log/typed"
                 mapfile -t expected < "$here/tests/log/expected" ;;
        failures) file="$here/tests/kernels/failures"; rtti=1; services="first display console disk files"; disk="$out/disk.img"
                 run="$here/tests/failures"
                 mapfile -t expected < "$here/tests/failures/expected" ;;
        pc)      file="$here/src"; rtti=1; services="first display console disk files"; in_kernel="$out/disk.img"; pc=1; type="$here/tests/pc/typed"
                 mapfile -t expected < "$here/tests/pc/expected" ;;
        usb)     file="$here/src"; rtti=1; services="first display console disk files usb"; in_kernel="$out/disk.img"; pc=1; type="$here/tests/pc/typed-usb"
                 usb="usb-hub,port=1 usb-hub,port=1.3 usb-kbd,port=1.3.2 usb-mouse,port=2"
                 mapfile -t expected < "$here/tests/pc/expected-usb" ;;
        tablet)  file="$here/src"; rtti=1; services="first display console disk files usb"; disk="$out/disk.img"; memory=512; tablet=1
                 run="$here/tests/tablet"; type="$here/tests/tablet/typed"
                 mapfile -t expected < "$here/tests/tablet/expected" ;;
        mouse)   file="$here/src"; rtti=1; services="first display console disk files usb"; disk="$out/disk.img"; memory=512; usb="usb-mouse usb-kbd"
                 run="$here/tests/tablet"; type="$here/tests/tablet/typed-mouse"
                 mapfile -t expected < "$here/tests/tablet/expected-mouse" ;;
        wheel-setting) file="$here/src"; rtti=1; services="first display console disk files usb"; disk="$out/disk.img"; memory=512; usb="usb-mouse usb-kbd"; stick="$out/stick.img"
                 run="$here/tests/tablet"; type="$here/tests/tablet/typed-inverted"
                 mapfile -t expected < "$here/tests/tablet/expected-inverted" ;;
        hangs)   file="$here/tests/kernels/hangs"; pc=1; type="$here/tests/pc/typed-hangs"; restart=15; limit=5
                 expected=('hangs: started' 'kernel: the time limit ended' 'restarted') ;;
        keys)    file="$here/tests/kernels/keys"; pc=1; type="$here/tests/pc/typed-keys"; port=1; port_is_used=1
                 expected=('keys: 1E, status *' 'keys: 9E, status *') ;;
        pc-fault) file="$here/tests/stops/executed-data"; pc=1; type="$here/tests/pc/typed-fault"; memory=9216; restart=20; port=1
                 mapfile -t expected < <(cat "$here/tests/pc/expected-fault"; sed -n 's|^// expect: ||p' "$file"/*.ghul) ;;
        calls)   file="$here/src"; rtti=1; services="first display console disk files"; disk="$out/disk.img"; memory=512
                 run="$here/tests/calls/asker"
                 expected=('the: 2' 'cat: 1' 'and: 1' 'hat: 1' 'first: asker exited with status 0') ;;
        links)   file="$here/src"; rtti=1; services="first display console disk files"; disk="$out/disk.img"; memory=512
                 run="$here/tests/links"
                 mapfile -t expected < "$here/tests/links/expected" ;;
        program-*) file="$here/tests/kernels/program"
                 run="$here/tests/works/run-probe.ghul $here/tests/works/${name#program-}/${name#program-}.ghul"
                 expected=('probe: works' 'the process exited with status 0' 'kernel: has all its memory' 'kernel: works') ;;
        stops/*) file="$here/tests/$name"; want=1
                 mapfile -t expected < <(sed -n 's|^// expect: ||p' "$file"/*.ghul) ;;
    esac

    mkdir -p "$out"
    if [[ -n "$in_kernel" ]] && ! put_system "$out" "$in_kernel" "$(case "$name" in stick) echo saved ;; proxy-stick) echo proxy ;; pc-restarts) echo restarts ;; *) echo system ;; esac)" > "$out/system.log" 2>&1; then
        echo "failed: $name:"; tail -5 "$out/system.log"
        return 1
    fi

    if ! OUT="$out" PROGRAM="$file" RUN="$run" MODULES="$modules" RTTI="$rtti" SERVICES="$services" DISK="$in_kernel" RESTART_SECONDS="$restart" TIME_LIMIT="$limit" SERIAL_PORT="$port_is_used" SCREEN_SIZE="$size" "$here/build.sh" > "$out/build.log" 2>&1; then
        echo "failed: $name doesn't build:"; grep -E 'error|undefined' "$out/build.log" | sort -u | head -5
        return 1
    fi

    if [[ -n "$disk" ]]; then
        "$here/files/image.sh" "$disk" make 4096 || return 1
        if [[ "$name" == starts || "$name" == reserves ]]; then
            "$here/files/image.sh" "$disk" put program "$out/program/program.elf" || return 1
        elif [[ "$name" == system ]]; then
            "$here/files/image.sh" "$disk" put program "$out/program/program.elf" && "$here/files/image.sh" "$disk" put start "$here/tests/system/start" || return 1
        elif [[ "$name" == tablet || "$name" == mouse || "$name" == wheel-setting ]]; then
            "$here/files/image.sh" "$disk" put program "$out/program/program.elf" && "$here/files/image.sh" "$disk" put start "$here/tests/system/start" || return 1
        elif [[ "$name" == proxy ]]; then
            peer="$("$here/proxy/start.sh" "$out")" || { echo "failed: $name:"; tail -5 "$out/proxy.log"; return 1; }
            connected=user
            for file in network "$here/tests/proxy/start"; do
                "$here/files/image.sh" "$disk" put "$(basename "$file")" "$([[ "$file" == network ]] && echo "$out/network.txt" || echo "$file")" || return 1
            done
            "$here/files/image.sh" "$disk" put program "$out/program/program.elf" || return 1
        elif [[ "$name" == dev-box ]]; then
            put_dev_box "$out"
            printf 'address 10.0.2.15/24\ngateway 10.0.2.2\nproxy 10.0.2.2:4680\n' > "$out/network.txt"
            peer="$("$here/file-server/start.sh" "$out")" || { echo "failed: $name:"; tail -5 "$out/file-server.log"; return 1; }
            connected=user
            "$here/files/image.sh" "$disk" put network "$out/network.txt" && "$here/files/image.sh" "$disk" put start "$here/tests/dev-box/start" &&
                "$here/files/image.sh" "$disk" put program "$out/program/program.elf" || return 1
        elif [[ "$name" == recorder ]]; then
            start_receiver "$out" || { echo "failed: $name:"; tail -5 "$out/receiver.log"; return 1; }
            "$here/files/image.sh" "$disk" put network "$out/network.txt" && "$here/files/image.sh" "$disk" put start "$here/tests/recorder/start" &&
                "$here/files/image.sh" "$disk" put program "$out/program/program.elf" || return 1
        elif [[ "$name" == saved ]]; then
            "$here/files/image.sh" "$disk" put program "$out/program/program.elf" && "$here/files/image.sh" "$disk" put start "$here/tests/saved/start" &&
                "$here/files/image.sh" "$disk2" make 1024 || return 1
            OUT="$out" DISK="$disk" DISK2="$disk2" TYPE="$here/tests/saved/typed" TIMEOUT="${TIMEOUT:-180}" "$here/run.sh" > "$out/turned-off" 2>&1
            for image in "$disk" "$disk2"; do
                "$here/files/image.sh" "$image" check > "$out/check" 2>&1 || { echo "failed: $name, after the machine was turned off: $(cat "$out/check")"; return 1; }
            done
        elif [[ "$name" == crashes || "$name" == crashes-alone ]]; then
            put_crashes "$out" "$disk" "$name" > "$out/tools.log" 2>&1 || { echo "failed: $name:"; tail -5 "$out/tools.log"; return 1; }
        elif [[ "$name" == failures ]]; then
            "$here/files/image.sh" "$disk" put program "$out/program/program.elf" && "$here/files/image.sh" "$disk" put start "$here/tests/failures/start" || return 1
        elif [[ "$name" == log ]]; then
            "$here/files/image.sh" "$disk" put program "$out/program/program.elf" && "$here/files/image.sh" "$disk" put start "$here/tests/log/start" || return 1
        elif [[ "$name" == restarts ]]; then
            "$here/files/image.sh" "$disk" put program "$out/program/program.elf" && "$here/files/image.sh" "$disk" put start "$here/tests/restarts/start" || return 1
        elif [[ "$name" == assigns ]]; then
            for file in program console disk; do
                "$here/files/image.sh" "$disk" put "$file" "$out/$file/program.elf" || return 1
            done
            disk2="$out/disk2.img"; truncate -s 0 "$disk2"; truncate -s 16M "$disk2"
        elif [[ "$name" == calls ]]; then
            put_counter "$out" "$disk" > "$out/counter.log" 2>&1 || { echo "failed: $name:"; tail -5 "$out/counter.log"; return 1; }
        elif [[ "$name" == links ]]; then
            put_linker "$out" "$disk" > "$out/linker.log" 2>&1 || { echo "failed: $name:"; tail -5 "$out/linker.log"; return 1; }
        elif [[ "$name" == files ]]; then
            OUT="$out" DISK="$disk" TIMEOUT="${TIMEOUT:-180}" "$here/run.sh" > "$out/first" 2>&1
        fi
    fi

    # Start it with a fast stick and turn it off while it writes, then with a slow one behind a hub. The last time is below.
    if [[ "$name" == stick ]]; then
        {
            "$here/files/image.sh" "$out/before.img" make 1024
            OUT="$out/tool" "$here/services/usb/test.sh" make "$out/new-stick.img" "$out/before.img"
            cp "$out/new-stick.img" "$stick"

            # Another stick, to plug in after the first one is unplugged.
            "$here/files/image.sh" "$out/other.img" make 1024
            "$here/files/image.sh" "$out/other.img" directory elsewhere
            OUT="$out/tool" "$here/services/usb/test.sh" make "$out/other-stick.img" "$out/other.img"
            sed "s|@other@|$out/other-stick.img|" "$here/tests/saved/typed-unplug" > "$type"
        } > "$out/stick.log" 2>&1 || { echo "failed: $name:"; tail -5 "$out/stick.log"; return 1; }

        OUT="$out" STICK="$stick" TYPE="$here/tests/saved/typed" TIMEOUT="${TIMEOUT:-180}" "$here/run.sh" > "$out/turned-off" 2>&1
        check_stick "$out" > "$out/check" 2>&1 || { echo "failed: $name, after the machine was turned off: $(cat "$out/check" "$out/turned-off")"; return 1; }
        OUT="$out" STICK="$stick" USB="usb-hub,port=1 usb-storage,drive=stick,id=stick,port=1.2" TIMEOUT="${TIMEOUT:-180}" "$here/run.sh" > "$out/behind-hub" 2>&1
        check_stick "$out" > "$out/check" 2>&1 || { echo "failed: $name, behind a hub: $(cat "$out/check" "$out/behind-hub")"; return 1; }
    fi

    if [[ "$name" == wheel-setting ]]; then
        printf 'invert-wheel 0627:0001\ntime-offset -3:30\nnewer 1\n' > "$out/settings.txt"
        {
            "$here/files/image.sh" "$out/before.img" make 1024
            OUT="$out/tool" "$here/services/usb/test.sh" make "$stick" "$out/before.img" /dev/null "$out/settings.txt"
        } > "$out/stick.log" 2>&1 || { echo "failed: $name:"; tail -5 "$out/stick.log"; return 1; }
    fi

    # Start it with a stick that doesn't have the network's settings, and with wrong ones. The time with the right ones is below.
    if [[ "$name" == proxy-stick ]]; then
        peer="$("$here/proxy/start.sh" "$out")" || { echo "failed: $name:"; tail -5 "$out/proxy.log"; return 1; }
        connected=user
        echo "address 10.0.2.15" > "$out/wrong.txt"
        {
            "$here/files/image.sh" "$out/before.img" make 1024
            # A setting that only a newer version would know.
            { cat "$out/network.txt"; echo "newer 1"; } > "$out/newer.txt"

            for file in none wrong newer; do
                settings=(); [[ "$file" == none ]] || settings=("$out/$file.txt")
                OUT="$out/tool" "$here/services/usb/test.sh" make "$out/$file-stick.img" "$out/before.img" "${settings[@]}"
            done
            cp "$out/newer-stick.img" "$stick"
        } > "$out/stick.log" 2>&1 || { echo "failed: $name:"; tail -5 "$out/stick.log"; kill "$peer"; return 1; }

        for file in none wrong; do
            # One of them is also without a screen.
            OUT="$out" NO_SCREEN="$([[ "$file" != wrong ]] || echo 1)" STICK="$out/$file-stick.img" NETWORK=user NETWORK_CARD=igb MEMORY=512 TIMEOUT="${TIMEOUT:-180}" "$here/run.sh" > "$out/$file" 2>&1
        done
    fi

    if [[ "$name" == network* ]] && ! start_peer "$out" "$([[ "$name" == *-frames ]] && echo frames || echo messages)"; then
        echo "failed: $name:"; tail -5 "$out/peer.log"
        return 1
    fi

    # The firmware writes to the serial port too, before the kernel starts. The text up to there is removed below.
    serial="$(OUT="$out" RESETS="$resets" PROCESSOR="$processor" TYPE="$type" DISK="$disk" DISK2="$disk2" PC="$pc" PORT="$port" USB="$usb" TABLET="$tablet" USB_OPTIONS="$usb_options" STICK="$stick" NETWORK="$connected" NETWORK_CARD="$network_card" NO_LINK="${network_card:+1}" MEMORY="$memory" PROCESSORS="$processors" NO_SCREEN="$no_screen" SCREEN_MEMORY="${size:+64}" SIZE="$first_size" TIMEOUT="${TIMEOUT:-180}" "$here/run.sh" 2>&1)"; status=$?
    [[ -n "$peer" ]] && kill "$peer"

    [[ -n "$pc" ]] || serial="$(tr -d '\r' <<< "$serial" | sed '1,/^BdsDxe: starting/d')"

    # The expected lines are from both times that this test starts the machine.
    [[ "$name" == saved ]] && serial+=$'\n'"$(tr -d '\r' < "$out/turned-off")"

    if [[ "$name" == recorder ]]; then
        check_recording "$out" > "$out/check" 2>&1 || { echo "failed: $name: $(cat "$out/check")"; return 1; }
    fi

    [[ "$name" == proxy-stick ]] && serial+=$'\n'"$(cat "$out/none" "$out/wrong" | tr -d '\r')"

    if [[ "$name" == stick ]]; then
        serial+=$'\n'"$(cat "$out/turned-off" "$out/behind-hub" | tr -d '\r')"
        check_stick "$out" > "$out/check" 2>&1 || { echo "failed: $name, after it was unplugged: $(cat "$out/check")"; return 1; }
        OUT="$out/tool" "$here/services/usb/test.sh" get "$out/other-stick.img" "$out/after.img" &&
            "$here/files/image.sh" "$out/after.img" check && "$here/files/image.sh" "$out/after.img" list > "$out/other-files" &&
            grep -q after "$out/other-files" || { echo "failed: $name: the other stick doesn't have what was saved on it"; return 1; }
    fi

    for line in "${expected[@]}"; do
        found=
        while IFS= read -r had; do
            # $line isn't quoted, so that * matches anything.
            [[ "$had" == $line ]] && found=1
        done <<< "$serial"

        if [[ -z "$found" || $status != "$want" ]]; then
            echo "failed: $name (status $status, wanted $want): no line '$line' in:"
            sed 's/^/    /' <<< "$serial"
            return 1
        fi
    done

    if [[ "$name" == dev-box ]] && ! check_dev_box "$out" > "$out/check" 2>&1; then
        echo "failed: $name: the files on this computer aren't right:"; cat "$out/check"
        return 1
    fi

    if [[ -n "$disk" ]] && ! "$here/files/image.sh" "$disk" check > "$out/check" 2>&1; then
        echo "failed: $name: $(cat "$out/check")"
        return 1
    fi

    # The first program saves this file to the disk before the machine stops.
    if [[ "$name" == system ]] && ! { "$here/files/image.sh" "$disk" get wrote "$out/wrote" && cmp "$out/wrote" "$here/tests/system/wrote"; }; then
        echo "failed: $name: what the program wrote isn't on the disk"
        return 1
    fi

    if [[ ( "$name" == screen || "$name" == wide-screen ) ]] && ! { draw_quarters "${first_size:-1280x800}" > "$out/quarters.ppm" && draw_quarters "${first_size:-1280x800}" second > "$out/opposite.ppm" && cmp "$out/quarters.ppm" "$out/screen.ppm" &&
        cmp "$out/quarters.ppm" "$out/hidden.ppm" && cmp "$out/opposite.ppm" "$out/second.ppm" && cmp "$out/quarters.ppm" "$out/first.ppm"; }; then
        echo "failed: $name: the screenshot isn't what was drawn"
        return 1
    fi

    if [[ -n "$port" && "$(grep -c '^starting: the kernel' "$out/port")" != "$port_is_used" ]]; then
        echo "failed: $name: the kernel's text is on a serial port that it shouldn't use, or isn't on one that it should"
        return 1
    fi

    if [[ "$name" == usb ]] && cmp -s "$out/before.ppm" "$out/after.ppm"; then
        echo "failed: $name: the pointer doesn't move when nothing else is drawn"
        return 1
    fi

    if [[ -e "$here/tests/$name/pictures" ]] && ! (cd "$out" && sha256sum --check --quiet "$here/tests/$name/pictures"); then
        echo "failed: $name: a screenshot has changed. Look at those in $out, and if they are right, put their sums in tests/$name/pictures"
        return 1
    fi

    # ghul-link has to make the same file here as on Linux.
    if [[ "$name" == links ]] && ! { "$here/files/image.sh" "$disk" get made "$out/made" && cmp "$out/made" "$out/same"; }; then
        echo "failed: $name: it isn't what ghul-link makes on Linux"
        return 1
    fi

    [[ ${#expected[@]} != 0 ]] || { echo "failed: $name expects nothing"; return 1; }
    echo "passed: $1"
}
export -f check

# The tests keep what they compile in out/kept (see keep_built in tools.sh). Delete what wasn't used for two days.
[[ ! -d "$here/out/kept" ]] || find "$here/out/kept" -mindepth 1 -maxdepth 1 -mtime +1 -exec rm -rf {} +

names=("$@")
if [[ ${#names[@]} == 0 ]]; then
    names=(projects format bigint memory intel-screen fonts volume examples hello older-processor processors-{1,2,3,4} multiprocessor smp-{2,3,4,cores}-multiprocessor smp-{2,3,4}-{several,messages} smp-4-{starts,files,network,slices,fairness,arguments,fuzz} damaged several fairness messages console files starts reserves shares undone addresses pieces slices assigns network network-frames network-intel network-intel-frames network-protocols requests proxy proxy-stick proxy-services file-server mount dev-box recorder screen-stream remote image screen wide-screen shown windows two-windows groups shapes large-screen resizes pictures modules system saved fat stick pc pc-fault usb mouse wheel-setting tablet keys hangs processes shell-source crashes crashes-alone restarts pc-restarts failures log library calls links)
    for file in "$here"/tests/{works,stops,programs}/*/; do
        file="${file#"$here/tests/"}"
        names+=("${file%/}")
    done

    # Also run the tests that don't use parts of the kernel as programs.
    for file in $(grep -LE 'Clock|Memory|Machine' "$here"/tests/works/*/*.ghul); do
        names+=("program-$(basename "$file" .ghul)")
    done

    names+=(without-llvm-{several,console,library,program-exception} without-llvm-programs/{hello,awaits,collected,exception,library-names,math,null-reference})
fi

if printf '%s\n' "${names[@]}" | xargs -P "${JOBS:-4}" -I{} bash -c 'check "$1"' _ {}; then
    echo "all ${#names[@]} tests passed"

    if [[ $# == 0 ]]; then
        echo "not run: compiler/test.sh and shell/test.sh, which need the compiler as a program for the system. shell/test.sh"
        echo "compares screenshots of the examples and the console, so run it too if you change what is on the screen"
    fi
else
    echo "some tests failed" >&2
    exit 1
fi
