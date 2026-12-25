#!/usr/bin/env bash
# Makes an image of a disk that starts the shell, with all it needs to compile what is typed.
#
#   shell/system.sh <image> [<file>...]   puts each file in the top directory, or in `tools` if its name
#                                         ends with .elf
#
# The compiler is built first if it isn't in $BUILT (default: out/compiler), which takes minutes and 8 GB of
# memory. The machine needs 2 GB:
#   SERVICES="first console disk files" PROGRAM=src RTTI=1 RUN=shell ./build.sh
#   DISK=<image> MEMORY=2048 KEYBOARD=1 ./run.sh
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

image="$1"; shift
built="${BUILT:-$root/out/compiler}"
work="$(mktemp -d)"
trap 'rm -rf "${work:?}"' EXIT
mkdir -p "$built"

"$here/../compiler/build.sh" "$built"
RTTI=1 OPTIMISE=1 build_program "$built/shell" "$here"

tree="$work/system"
"$here/../compiler/tree.sh" "$tree" "$built/compiler/program.elf"
cp "$built/compiler/server.elf" "$tree/compiler-server"
mkdir -p "$tree"/{line/support,os/services/files}
cp -r "$root"/{format,connection,library} "$tree/os"
cp "$root/services/files/files.ghul" "$tree/os/services/files"
cp "$here"/line/*.ghul "$tree/line/support"
find "$tree/os" -type f ! -name '*.ghul' -delete
rm -rf "${tree:?}"/os/{format,connection}/tests
as --defsym PROGRAM=1 "$root/library/library.s" -o "$tree/parts/library.o"
{
    # A line mostly runs once, and optimizing takes much longer than that saves.
    sed '/^--optimise$/{n;s/.*/0/}' "$tree/arguments"
    printf '%s\n' --native-input parts/library.o
    for name in format connection library services/files; do
        printf '%s\n' --library-source "${name//\//-}@0.0.0=os/$name"
    done
    printf '%s\n' --library-source line@0.0.0=line/support --rtti-roots
    (cd "$tree" && find os/{format,connection,library,services} -name '*.ghul' | sort)
    printf '%s\n' line/support/show.ghul line/support/kept.ghul
} > "$tree/server-arguments"
{ cat "$tree/server-arguments"; printf '%s\n' -o line/program line/line.ghul; } > "$tree/line-arguments"

put() { "$root/files/image.sh" "$image" put "$@"; }

"$root/files/image.sh" "$image" make 16384
echo shell > "$work/start"
put start "$work/start"
put shell "$built/shell/program.elf"
put system "$tree"
mkdir "$work/tools"

for file in "$@"; do
    if [[ "$file" == *.elf ]]; then cp "$file" "$work/tools/$(basename "$file" .elf)"; else put "$(basename "$file")" "$file"; fi
done

put tools "$work/tools"
