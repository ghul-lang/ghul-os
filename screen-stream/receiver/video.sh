#!/usr/bin/env bash
# Makes a video from a recording of the screen. It needs ffmpeg.
#
#   screen-stream/receiver/video.sh <recording> <video> [<option of ffmpeg>...]
#
# RATE is the number of pictures for each second, which is 30 without it. The default options keep each pixel's color: H.264 without loss, which not
# every player can show. For a video that they can, give options such as: -c:v libx264 -crf 18 -pix_fmt yuv420p
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
receiver="${RECEIVER:-$here/../../out/screen-receiver/ghul-os-screen-receiver}"
recording="$1" video="$2"
shift 2
[[ $# != 0 ]] || set -- -c:v libx264rgb -crf 0 -preset veryfast
[[ -x "$receiver" ]] || "$here/build.sh"
size="$("$receiver" about "$recording" | grep -E '^[0-9]+x[0-9]+$')" || { echo "$recording doesn't have a recording" >&2; exit 1; }
"$receiver" video "$recording" "${RATE:-30}" |
    ffmpeg -nostdin -y -loglevel error -f rawvideo -pixel_format bgr0 -video_size "$size" -framerate "${RATE:-30}" -i - "$@" "$video"
