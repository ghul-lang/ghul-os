#!/usr/bin/env bash
# Makes the fonts in this folder from Fira Code, on Linux, or draws a picture of text in one.
#
#   fonts/make.sh                                        makes every size again, in this folder
#   fonts/make.sh <folder>                               makes them in that folder
#   fonts/make.sh sample <font> <text file> <picture>    a PGM picture of the text
#
#   LIGATURES       off, usual or all, for a picture (default: usual)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="$here/../out/fonts"
tool="$out/make"
release=https://github.com/tonsky/FiraCode/releases/download/6.2/Fira_Code_v6.2.zip
sum=0949915ba8eb24d89fd93d10a7ff623f42830d7c5ffc3ecbf960e4ecad3e3e79

mkdir -p "$out"
exec 9> "$out/lock"
flock 9

if [[ ! -e "$tool" || -n "$(find "$here" "$GHUL_COMPILER" -newer "$tool" -type f \( -name '*.ghul' -o -name ghul-compiler \))" ]]; then
    build_linux "$tool" "$here/make"
fi

if [[ "${1:-}" == sample ]]; then
    "$tool" sample "$2" "$3" "${LIGATURES:-usual}" "$4"
    exit
fi

if [[ ! -e "$out/FiraCode-Regular.ttf" ]]; then
    curl -fsSL --retry 5 -o "$out/fira-code.zip" "$release"
    sha256sum --check --quiet <<< "$sum  $out/fira-code.zip"
    unzip -p "$out/fira-code.zip" ttf/FiraCode-Regular.ttf > "$out/part"
    mv "$out/part" "$out/FiraCode-Regular.ttf"
fi

"$tool" make "$out/FiraCode-Regular.ttf" "${1:-$here}"
