#!/usr/bin/env bash
# Makes videos to share from one that demo/record.sh recorded. Give it the names without an extension:
#
#   demo/share.sh <video.mkv> <name>
#
#   <name>.mp4      H.264, which every browser and phone can play
#   <name>-av1.mp4  AV1, which is about half the size. A page can offer it first, with the other one after it
#
# Both have 4:2:0 colors, which is one color for each four pixels, and start to play before they are fully loaded.
set -euo pipefail

video="$1"
name="$2"
# Without these, players would guess how to turn the colors back into RGB.
colors=(-colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv)
convert="scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int+full_chroma_inp,format=yuv420p"

ffmpeg -hide_banner -loglevel error -y -i "$video" -vf "$convert" -c:v libx264 -preset slow -crf 14 \
    -g 120 "${colors[@]}" -movflags +faststart "$name.mp4" &
ffmpeg -hide_banner -loglevel error -y -i "$video" -vf "$convert" -c:v libsvtav1 -preset 5 -crf 24 \
    -g 240 "${colors[@]}" -movflags +faststart "$name-av1.mp4" &
wait -n
wait -n
ls -l "$name.mp4" "$name-av1.mp4"
