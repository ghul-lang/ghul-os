#!/usr/bin/env bash
# Records a video of the system in QEMU: 1920x1080 pixels, and 60 frames in each second of the machine's time. This stops
# the machine for each frame, so the video is right however long that takes.
#
#   demo/record.sh <scenario> <video.mkv>
#
#   OUT     where the kernel's directory `esp` is, such as an unpacked release (default: out)
#   DISK    a file to use as the machine's disk, which this changes. DISK2 is a second one, for the directory `saved`
#   WORK    a directory for the frame that is being taken and QEMU's files. It is faster in memory (default: a new one
#           in /dev/shm)
#   MEMORY  how many megabytes of memory the machine has (default: 3072)
#   LIMIT   how many frames to wait for a text at most (default: 7200, which is two minutes)
#   SPEED   how much faster the video is in a wait that wasn't measured (default: 4)
#   QEMU    the QEMU to run (default: qemu-system-x86_64)
#   RATE    how many instructions the machine runs in a nanosecond, for a QEMU with demo/qemu.patch (default: 1)
#   SEED    a number that chooses the times between keys and the paths of the pointer (default: 1). The same number gives
#           the same video
#   HOLD=0  leave out the `hold` lines of the scenario, so that everything is at the speed of the machine
#   KVM=1   run on this computer's processor without stopping. This measures the waits, and doesn't make a video. The
#           pictures are saved, so it is also a quick way to try a scenario
#
# The video is lossless, in H.264 with RGB colors. Few players can show it, so demo/share.sh makes others from it. This
# needs ffmpeg and ImageMagick.
#
# QEMU counts the instructions that the machine runs, and its clocks and timers all follow the count. So the machine's
# time stops with the machine, and a busy computer doesn't change the video. In QEMU as it is released, an instruction
# takes at least a nanosecond. A current PC runs about seven in that time, so programs would be slower than on a PC, and the
# monitor would show a busy processor. demo/qemu.patch lets RATE choose how many there are. Even then, a wait for a text
# isn't exactly as long as on a PC. To make each wait as long as it really is, measure them first:
#
#   KVM=1 demo/record.sh <scenario> <measured.mkv>             writes measured.waits
#   demo/record.sh <scenario> <first.mkv>                      writes first.waits
#   REAL=measured.waits COUNTED=first.waits demo/record.sh <scenario> <video.mkv>
#
# The last one changes the speed of each wait by the time in the second file divided by the time in the first.
# Everything else in the video is always at the speed of the machine's own clock.
#
# Each line of the scenario is one of these. It is ignored if it is empty or starts with #:
#
#   scene <name> <x> <y> <width> <height>
#                                start a part of the video, and say which part of the screen is interesting in it
#   wait <text>                  record until the serial port has the text, after the place where the last one was. You
#                                can write the end of a line as \r
#   pause <seconds>              record for that long
#   hold <seconds>               stop the machine, and record the same frame for that long
#   caption <text>               show the text in the subtitles from here, until the next caption. Without a text, this
#                                ends the one before
#   type <text>                  type the text, about as fast as a person does
#   key <key>...                 press keys, with a short time between them. Join keys with a dash to press them together
#   move <x> <y> <seconds>       move the mouse's pointer to a place on the screen
#   press <button>               hold a mouse button, and `release <button>` lets it go
#   picture <name>               also save the screen, as <name>.png in the directory of the video
#
# The names of the keys are QEMU's (QKeyCode), such as ret, tab, esc, up, home, ctrl-c or alt-f4.
#
# Beside the video, this writes <video>.scenes: each scene's name, its first frame, how many frames it has, and its part
# of the screen. <video>.vtt has the captions, as subtitles for a web page. <video>.waits has the line of each wait and the machine's seconds that it took, and <video>.serial has
# what the serial port wrote.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$here/.."

scenario="$(realpath "$1")"
video="$(realpath -m "$2")"
name="${video%.*}"
out="$(realpath "${OUT:-$root/out}")"
work="${WORK:-$(mktemp -d /dev/shm/ghul-os-record.XXXXXX)}"
limit="${LIMIT:-7200}"
kvm="${KVM:-0}"

# How fast the video is in each wait, by the number of its line.
declare -A speeds=()
if [[ -n "${REAL:-}" ]]; then
    while read -r number speed; do speeds[$number]=$speed; done < <(
        awk 'NR == FNR { real[$1] = $2; next } $1 in real { print $1, $2 / (real[$1] > 0.02 ? real[$1] : 0.02) }' "$REAL" "$COUNTED"
    )
fi

machine=""
trap '[[ -n "$machine" ]] && kill "$machine" 2> /dev/null; rm -rf "${work:?}"' EXIT

cp /usr/share/OVMF/OVMF_VARS_4M.fd "$work/vars.fd"
mkfifo "$work"/{control.in,control.out,frames,never}
: > "$work/serial"; : > "$name.waits"; : > "$name.scenes"
echo WEBVTT > "$name.vtt"

disks=()
number=1
for file in ${DISK:+"$DISK"} ${DISK2:+"$DISK2"}; do
    disks+=(-drive "if=none,id=disk$number,format=raw,cache=unsafe,aio=threads,file=$file" -device "virtio-blk-pci,drive=disk$number,disable-legacy=on")
    number=$((number + 1))
done

processor=(-machine q35,accel=tcg -icount shift=0)
((kvm)) && processor=(-machine q35,accel=kvm)

# The PC's clock starts at a fixed time and counts the machine's time.
QEMU_INSTRUCTIONS_PER_NS="${RATE:-1}" "${QEMU:-qemu-system-x86_64}" \
    "${processor[@]}" -cpu qemu64,-svm,+rdrand -m "${MEMORY:-3072}" -display none -net none -no-reboot \
    -rtc base=2027-01-01T10:08:00,clock=vm \
    -vga none -device VGA,edid=on,xres=1920,yres=1080 \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file="$work/vars.fd" \
    -drive if=none,id=boot,format=raw,file=fat:rw:"$out/esp" -device virtio-blk-pci,drive=boot,disable-legacy=off \
    -device isa-debug-exit,iobase=0x501,iosize=4 \
    "${disks[@]}" -serial "file:$work/serial" -monitor none \
    -chardev "pipe,id=control,path=$work/control" -mon chardev=control,mode=control -S 2> "$work/errors" &
machine=$!

exec 7<> "$work/control.in" 8<> "$work/control.out"

# Each frame of the video is a picture in the PPM format.
encoder=""
if ((!kvm)); then
    ffmpeg -hide_banner -loglevel error -y -f image2pipe -framerate 60 -c:v ppm -i "$work/frames" \
        -c:v libx264rgb -preset ultrafast -qp 0 -g 300 "$video" &
    encoder=$!
    exec 9> "$work/frames"
fi

# ask <command>: gives QEMU a command, and sets `answer` to what it returns.
ask() {
    printf '%s\n' "$1" >&7
    while true; do
        IFS= read -r -t 20 answer <&8 || { echo "record: QEMU doesn't answer: $1" >&2; cat "$work/errors" >&2; exit 1; }
        case "$answer" in
            '{"return"'*) return ;;
            '{"error"'*)  echo "record: $1: $answer" >&2; exit 1 ;;
            *SHUTDOWN*)   finish ;;
        esac
    done
}

# read_time: adds the machine's time since the last call to `now`. It is the count of the chipset's timer, which has 24
# bits and counts 3579545 times a second. With KVM, it is this computer's time in the same counts.
read_time() {
    if ((kvm)); then
        now=$(((${EPOCHREALTIME/./} - started) * 3580 / 1000))
        return
    fi

    ask '{"execute":"human-monitor-command","arguments":{"command-line":"i /w 0x608"}}'
    local value="${answer##*= }"
    value=$((${value%%[!0-9a-fx]*} & 0xFFFFFF))
    now=$((now + ((value - last_value) & 0xFFFFFF)))
    last_value=$value
}

start_machine() { ((kvm)) || ask '{"execute":"cont"}'; }
stop_machine() { ((kvm)) || ask '{"execute":"stop"}'; read_time; }

# run_for <counts>: lets the machine run for about that long.
run_for() {
    start_machine
    local microseconds=$(($1 * 1000 / 3580 - 60))
    if ((microseconds > 0)); then
        printf -v microseconds '0.%06d' "$microseconds"
        read -r -t "$microseconds" <> "$work/never" || true
    fi
    stop_machine
}

# is_idle: whether the processor is waiting for an interrupt, so that nothing is being drawn.
is_idle() {
    ask '{"execute":"human-monitor-command","arguments":{"command-line":"info registers"}}'
    [[ "$answer" == *HLT=1* ]]
}

# frame [<counts>]: runs the machine for a sixtieth of a second, or for that many counts, and adds its screen to the video.
frame() {
    local i kind size

    due=$((due + ${1:-59659}))

    while ((due - now > 300)); do run_for $((due - now)); done

    ((kvm)) && return

    # If something is running, it could have drawn half of what it wants to. Wait up to 5 milliseconds for it.
    for ((i = 0; i < 10; i++)); do
        is_idle && break
        run_for 1790
    done

    ask "{\"execute\":\"screendump\",\"arguments\":{\"filename\":\"$work/frame.ppm\"}}"
    { read -r kind; read -r size; } < "$work/frame.ppm"

    # The firmware uses other sizes before it chooses one.
    shown="$work/frame.ppm"
    if [[ "$size" != "1920 1080" ]]; then
        cmp -s "$work/frame.ppm" "$work/small.ppm" || {
            cp "$work/frame.ppm" "$work/small.ppm"
            magick "$work/small.ppm" -background black -gravity center -extent 1920x1080 -depth 8 "$work/large.ppm"
        }
        shown="$work/large.ppm"
    fi
    add_frame
}

# add_frame: adds the picture that `frame` got last to the video.
add_frame() {
    cat "$shown" >&9
    recorded=$((recorded + 1))
    ((recorded % 600)) || echo "recorded $((recorded / 60)) seconds, at line $line"
}

# hold <frames>: adds the last picture again, without running the machine. KVM=1 can't stop the machine.
hold() {
    local i
    ((kvm || ! ${HOLD:-1})) && return
    for ((i = 0; i < $1; i++)); do add_frame; done
}

frames_for() { awk -v seconds="$1" 'BEGIN { printf "%d", seconds * 60 + 0.5 }'; }

pause() {
    local i
    for ((i = 0; i < $1; i++)); do frame; done
}

# wait_for <text>: records until the serial port has the text.
wait_for() {
    local i found start=$due counts=59659 text="${1//\\r/$'\r'}"
    ((kvm)) || counts="$(awk -v speed="${speeds[$line]:-${SPEED:-4}}" 'BEGIN { printf "%d", speed * 59659 }')"

    for ((i = 0; i < limit; i++)); do
        found="$(tail -c +$((at + 1)) "$work/serial" | LC_ALL=C grep -abo -F -m1 -- "$text" | head -1 || true)"
        if [[ -n "$found" ]]; then
            at=$((at + ${found%%:*} + ${#text}))
            awk -v line="$line" -v counts=$((due - start)) 'BEGIN { print line, counts / 3579545 }' >> "$name.waits"
            return
        fi
        frame "$counts"
    done

    echo "record: line $line: the serial port doesn't have '$1'. The end of it:" >&2
    tail -c 600 "$work/serial" | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' >&2
    ask "{\"execute\":\"screendump\",\"arguments\":{\"filename\":\"$work/frame.ppm\"}}"
    magick "$work/frame.ppm" "$(dirname "$video")/failed.png"
    failed=1
    finish
}

# send <event>...: gives the machine events from the keyboard or the mouse. QEMU only allows that while it runs.
send() {
    local IFS=,
    start_machine
    ask "{\"execute\":\"input-send-event\",\"arguments\":{\"events\":[$*]}}"
    stop_machine
}

key_event() { event="{\"type\":\"key\",\"data\":{\"down\":$2,\"key\":{\"type\":\"qcode\",\"data\":\"$1\"}}}"; }

# strike <key>[-<key>...]: presses keys together, and then releases them.
strike() {
    local names key events=()
    IFS=- read -r -a names <<< "$1"
    for key in "${names[@]}"; do key_event "$key" true; events+=("$event"); done
    send "${events[@]}"
    pause 2
    events=()
    for key in "${names[@]}"; do key_event "$key" false; events=("$event" "${events[@]}"); done
    send "${events[@]}"
}

declare -A keys=(
    [' ']=spc ['-']=minus ['=']=equal ['[']=bracket_left [']']=bracket_right [';']=semicolon ["'"]=apostrophe
    ['`']=grave_accent ['\']=backslash [',']=comma ['.']=dot ['/']=slash
    ['!']=shift-1 ['@']=shift-2 ['#']=shift-3 ['$']=shift-4 ['%']=shift-5 ['^']=shift-6 ['&']=shift-7 ['*']=shift-8
    ['(']=shift-9 [')']=shift-0 ['_']=shift-minus ['+']=shift-equal ['{']=shift-bracket_left ['}']=shift-bracket_right
    [':']=shift-semicolon ['"']=shift-apostrophe ['~']=shift-grave_accent ['|']=shift-backslash ['<']=shift-comma
    ['>']=shift-dot ['?']=shift-slash
)

# key_gap <character>: sets `gap` to how many frames to wait after a key. A person is slower at the end of a word, and for
# keys that need Shift, and sometimes stops for a moment.
key_gap() {
    gap=$((1 + RANDOM % 3 + RANDOM % 3))
    case "$1" in
        " ")       gap=$((gap + RANDOM % 4)) ;;
        [a-z0-9]) ;;
        *)         gap=$((gap + 1 + RANDOM % 4)) ;;
    esac
    ((RANDOM % 28)) || gap=$((gap + 7 + RANDOM % 12))
}

type_text() {
    local i character key gap
    for ((i = 0; i < ${#1}; i++)); do
        character="${1:i:1}"
        case "$character" in
            [a-z0-9]) key="$character" ;;
            [A-Z])    key="shift-${character,}" ;;
            *)        key="${keys[$character]}" ;;
        esac
        strike "$key"
        key_gap "$character"
        pause "$gap"
    done
}

# move_to <x> <y> <frames>: moves the pointer as a hand does. It starts slowly, is fastest before the middle, and takes
# longer to stop. The path is a curve that leaves the straight line by up to an eighth of its length.
move_to() {
    local to_x to_y path
    path="$(awk -v x0="$x" -v y0="$y" -v x1="$1" -v y1="$2" -v n="$3" -v bend="$((RANDOM % 2001 - 1000))" -v peak="$((RANDOM % 301))" '
        function inside(value, last) { return value < 0 ? 0 : value > last ? last : value }
        BEGIN {
            bend = (bend < 0 ? -1 : 1) * (0.04 + 0.08 * (bend < 0 ? -bend : bend) / 1000)
            peak = 0.35 + peak / 1000                  # how far along the path the curve is furthest from the line
            power = log(0.5) / log(peak)
            for (i = 1; i <= n; i++) {
                t = 1 - (1 - i / n) ^ 1.35             # reaches the middle early
                s = t * t * t * (10 - 15 * t + 6 * t * t)
                side = i == n ? 0 : bend * sin(3.14159265 * s ^ power)
                printf "%d %d\n", inside(x0 + (x1 - x0) * s - (y1 - y0) * side, 1919) + 0.5, inside(y0 + (y1 - y0) * s + (x1 - x0) * side, 1079) + 0.5
            }
        }')"
    while read -r to_x to_y <&4; do
        ((to_x == x && to_y == y)) ||
            send "{\"type\":\"rel\",\"data\":{\"axis\":\"x\",\"value\":$((to_x - x))}}" "{\"type\":\"rel\",\"data\":{\"axis\":\"y\",\"value\":$((to_y - y))}}"
        x=$to_x; y=$to_y
        frame
    done 4<<< "$path"
}

# end_scene: adds the scene that has been recorded to the list.
end_scene() {
    [[ -z "$scene" ]] || echo "${scene%% *} $scene_start $((recorded - scene_start)) ${scene#* }" >> "$name.scenes"
    scene=""
}

# time_of <frame>: sets `time` to when the frame is shown, as subtitles have it.
time_of() {
    printf -v time '%02d:%02d:%02d.%03d' $(($1 / 216000)) $(($1 / 3600 % 60)) $(($1 / 60 % 60)) $(($1 % 60 * 1000 / 60))
}

# end_caption: adds the caption that has been shown to the subtitles.
end_caption() {
    local time
    [[ -n "$caption" ]] && ((recorded > caption_start)) && {
        time_of "$caption_start"; printf '\n%s --> ' "$time"
        time_of "$recorded"; printf '%s\n%s\n' "$time" "$caption"
    } >> "$name.vtt"
    caption=""
}

# finish: ends the video, when the scenario has ended or the machine has stopped itself.
finish() {
    end_scene
    end_caption
    if [[ -n "$encoder" ]]; then
        exec 9>&-
        wait "$encoder"
    fi
    cp "$work/serial" "$name.serial"
    printf 'recorded %d frames, which are %d:%02d minutes\n' "$recorded" $((recorded / 3600)) $((recorded / 60 % 60))
    exit "$failed"
}

due=0 recorded=0 now=0 last_value=0 at=0 failed=0 line=0 scene="" caption=""
shown=""
x=960 y=540
RANDOM="${SEED:-1}"

ask '{"execute":"qmp_capabilities"}'
((kvm)) && { started=${EPOCHREALTIME/./}; ask '{"execute":"cont"}'; }

while IFS= read -r text <&3 || [[ -n "$text" ]]; do
    line=$((line + 1))
    command="${text%% *}"
    rest="${text#"$command"}"; rest="${rest# }"
    case "$command" in
        ""|"#"*) ;;
        scene)   end_scene; scene="$rest"; scene_start=$recorded ;;
        caption) end_caption; caption="$rest"; caption_start=$recorded ;;
        wait)    wait_for "$rest" ;;
        pause)   pause "$(frames_for "$rest")" ;;
        hold)    hold "$(frames_for "$rest")" ;;
        type)    type_text "$rest" ;;
        key)     for key in $rest; do strike "$key"; pause 7; done ;;
        move)    read -r to_x to_y seconds <<< "$rest"; move_to "$to_x" "$to_y" "$(frames_for "$seconds")" ;;
        press)   send "{\"type\":\"btn\",\"data\":{\"down\":true,\"button\":\"$rest\"}}"; pause 4 ;;
        release) send "{\"type\":\"btn\",\"data\":{\"down\":false,\"button\":\"$rest\"}}"; pause 4 ;;
        picture)
            ask "{\"execute\":\"screendump\",\"arguments\":{\"filename\":\"$work/frame.ppm\"}}"
            magick "$work/frame.ppm" "$(dirname "$video")/$rest.png"
            echo "$rest at $((recorded / 3600)):$(printf %02d $((recorded / 60 % 60)))"
            ;;
        *)       echo "record: line $line isn't a command: $text" >&2; exit 1 ;;
    esac
done 3< "$scenario"

finish
