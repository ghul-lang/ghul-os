#!/usr/bin/env bash
# Prints the text in a picture of the screen, for a screen that is less than 1600 pixels wide.
#
#   fonts/read.sh <picture>             a PPM picture, as run.sh takes
#   fonts/read.sh <picture> <x> <y>     reads only a terminal's window, whose contents start there
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

tool="$here/../out/fonts/read"

# Only build the tool again if its source has changed. The lock stops two tests from building it at once.
mkdir -p "$(dirname "$tool")"
exec 9> "$tool.lock"
flock 9
[[ -e "$tool" && -z "$(find "$here" -newer "$tool" -name '*.ghul')" ]] || build_linux "$tool" "$here/read"
exec 9>&-

if [[ $# == 3 ]]; then
    # The user can have made the text larger, so read it with the next font too. Print it all at once, because `grep -q` stops
    # reading after the first line that it finds.
    text="$("$tool" "$here/fira-code-10x20.font" "$1" "$2" "$3" 100 30; "$tool" "$here/fira-code-12x24.font" "$1" "$2" "$3" 80 25)"
    echo "$text"
else
    "$tool" "$here/fira-code-8x16.font" "$1"
fi
