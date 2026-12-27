#!/usr/bin/env bash
# Makes a short video from parts of longer ones, as a list of edits says. Give it the list and the name of the result:
#
#   demo/cut.sh <edits> <name>
#
#   <name>.mp4         60 frames a second, without sound
#   <name>.vtt         the captions, as subtitles for a web page, if the list has any
#   <name>-poster.png  the frame that the list's `poster` line names
#
# Each line of the list is a part, in the order to show them:
#
#   <video> <first> <last> <speed> <zoom> <x> <y> [<zoom> <x> <y>]
#
#   video        a name that a `video <name> <file>` line gave. The file is relative to the list, and 1920 by 1080 pixels
#   first, last  the frames to show
#   speed        how many times faster than the original to show them
#   zoom, x, y   how much to enlarge, and the point of the original to have in the middle. With a second three, the
#                picture moves from the first to the second
#
# These lines are for the whole result, or for the parts after them:
#
#   size <width> <height>  how many pixels the result has (default: 1280 720)
#   quality <crf>          the quality of the result, for x264. A lower number is better (default: 21)
#   poster <frame>         a frame of the result to save as a picture
#   caption <text>         show the text in the subtitles until the next caption. Without a text, this ends the one before
#   card <seconds> <file>  show an SVG picture for that long. The file is relative to the list. The fonts that it names
#                          have to be installed, or in $XDG_DATA_HOME/fonts. demo/lines.svg uses Fira Sans and Fira Code
#   fast                   the next part is a fast-forward, so write its speed in the corner of the picture
#
# A line that starts with # is a comment.
set -euo pipefail

edits="$1"
name="$2"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
declare -A files
count=0
poster=0
jobs=()
width=1280 height=720
quality=21
fast=
total=0
caption=""
font="$(fc-match -f '%{file}' 'Fira Sans:medium')"

# time_of <frame>: writes when the frame is shown, as subtitles have it.
time_of() { awk -v f="$1" 'BEGIN { s = f / 60; printf "%02d:%02d:%06.3f", s / 3600, int(s / 60) % 60, s - int(s / 60) * 60 }'; }

# end_caption: adds the caption that has been shown to the subtitles.
end_caption() {
    if [[ -n "$caption" ]]; then
        printf '\n%s --> %s\n%s\n' "$(time_of "$caption_start")" "$(time_of "$total")" "$caption" >> "$work/captions"
    fi
    caption=""
}

while read -r first rest; do
    case "$first" in
        ''|'#'*) continue ;;
        video) read -r key file <<< "$rest"; files[$key]="$(dirname "$edits")/$file"; continue ;;
        poster) poster="$rest"; continue ;;
        size) read -r width height <<< "$rest"; continue ;;
        quality) quality="$rest"; continue ;;
        caption) end_caption; caption="$rest"; caption_start=$total; continue ;;
        fast) fast=1; continue ;;
        card)
            read -r seconds file <<< "$rest"
            frames="$(awk "BEGIN { printf \"%d\", $seconds * 60 }")"
            magick "$(dirname "$edits")/$file" -resize "${width}x$height!" "$work/card.png"
            ffmpeg -nostdin -hide_banner -loglevel error -y -loop 1 -framerate 60 -i "$work/card.png" -frames:v "$frames" \
                -vf "format=gbrp,setsar=1" -c:v libx264rgb -qp 0 -preset ultrafast "$work/$count.mkv"
            echo "file '$work/$count.mkv'" >> "$work/list"
            count=$((count + 1))
            total=$((total + frames))
            continue ;;
    esac

    read -r from to speed zoom x y zoom2 x2 y2 <<< "$rest"
    zoom2="${zoom2:-$zoom}"; x2="${x2:-$x}"; y2="${y2:-$y}"
    frames="$(awk "BEGIN { printf \"%d\", ($to - $from) / $speed }")"
    # The movement starts and ends slowly.
    at="(on/$frames)"
    ease="($at*$at*(3-2*$at))"
    # Twice the size first, since zoompan moves by whole pixels, which would show as shaking.
    filter="fps=60,trim=end_frame=$((to - from)),setpts=PTS/$speed,fps=60,scale=3840:2160:flags=lanczos"
    filter+=",zoompan=z='$zoom+($zoom2-$zoom)*$ease':x='2*($x+($x2-$x)*$ease)-iw/zoom/2':y='2*($y+($y2-$y)*$ease)-ih/zoom/2'"
    filter+=":d=1:s=${width}x$height:fps=60,trim=end_frame=$frames,setsar=1"
    if [[ -n "$fast" ]]; then
        filter+=",drawtext=fontfile='$font':text='fast-forward, ${speed}x':fontsize=$((height / 36)):fontcolor=white:box=1:boxcolor=0x2d5f96:boxborderw=$((height / 90)):x=w-tw-$((height / 24)):y=$((height / 24))"
        fast=
    fi
    total=$((total + frames))
    ffmpeg -nostdin -hide_banner -loglevel error -y -ss "$(awk "BEGIN { printf \"%.4f\", $from / 60 }")" -i "${files[$first]}" \
        -vf "$filter" -an -threads 2 -c:v libx264rgb -qp 0 -preset ultrafast "$work/$count.mkv" &
    jobs+=($!)
    echo "file '$work/$count.mkv'" >> "$work/list"
    count=$((count + 1))
    if ((${#jobs[@]} == 4)); then wait "${jobs[0]}"; jobs=("${jobs[@]:1}"); fi
done < "$edits"

for job in "${jobs[@]}"; do wait "$job"; done
end_caption
rm -f "$name.vtt"
[[ -e "$work/captions" ]] && { echo WEBVTT; cat "$work/captions"; } > "$name.vtt"

ffmpeg -nostdin -hide_banner -loglevel error -y -f concat -safe 0 -i "$work/list" \
    -vf "scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int+full_chroma_inp,format=yuv420p" \
    -an -c:v libx264 -preset veryslow -crf "$quality" -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv \
    -movflags +faststart "$name.mp4"
ffmpeg -nostdin -hide_banner -loglevel error -y -i "$name.mp4" -vf "select=eq(n\,$poster)" -frames:v 1 -update 1 "$name-poster.png"
ls -l "$name.mp4" "$name-poster.png"
