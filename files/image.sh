#!/usr/bin/env bash
# Makes and changes an image of a disk on Linux, with the file service's own code.
#
#   files/image.sh <image> make <blocks>          makes an image with that many blocks of 4 KB
#   files/image.sh <image> list                   lists every path, and the length of each file
#   files/image.sh <image> check                  reads every file, to find damage
#   files/image.sh <image> get <path> <file>      copies a file out
#   files/image.sh <image> put <path> <file>      copies in a file, or a directory and everything in it
#   files/image.sh <image> directory <path>       makes a directory
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

tool="${OUT:-$here/../out/files}/image"

# Only build the tool again if its source or the compiler has changed. The lock stops two tests from building it at once.
mkdir -p "$(dirname "$tool")"
exec 9> "$tool.lock"
flock 9

if [[ ! -e "$tool" || -n "$(find "$here" "$GHUL_COMPILER" -newer "$tool" -type f \( -name '*.ghul' -o -name ghul-compiler \))" ]]; then
    build_linux "$tool" "$here/tool"
fi

exec 9>&-

"$tool" "$@"
