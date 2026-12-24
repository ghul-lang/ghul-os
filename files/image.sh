#!/usr/bin/env bash
# Makes and changes an image of a disk on Linux, with the file service's own code.
#
#   files/image.sh <image> make <blocks>          a new one, with that many blocks of 4 KB
#   files/image.sh <image> list                   every path, with each file's length
#   files/image.sh <image> check                  reads everything
#   files/image.sh <image> get <path> <file>      copies a file out
#   files/image.sh <image> put <path> <file>      copies a file in, or a directory with all it has
#   files/image.sh <image> directory <path>       makes a directory
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

tool="${OUT:-$here/../out/files}/image"

# Built again only when something it is made of is newer, and by one test at a time.
mkdir -p "$(dirname "$tool")"
exec 9> "$tool.lock"
flock 9

if [[ ! -e "$tool" || -n "$(find "$here" "$GHUL_COMPILER" -newer "$tool" -type f \( -name '*.ghul' -o -name ghul-compiler \))" ]]; then
    build_linux "$tool" "$here"/*.ghul "$here/tool/main.ghul"
fi

exec 9>&-

"$tool" "$@"
