#!/usr/bin/env bash
# Makes an image of a disk that starts the shell, with all it needs to compile what is typed, and the editor.
#
#   shell/system.sh <image> [<file>...]   puts each file in the top directory, or in `tools` if its name
#                                         ends with .elf
#
# The compiler is built first if it isn't in $BUILT (default: out/compiler), which takes minutes and 5 GB of
# memory. The machine needs 2 GB:
#   SERVICES="first display console disk files" PROGRAM=src RTTI=1 RUN=shell ./build.sh
#   DISK=<image> MEMORY=3072 KEYBOARD=1 ./run.sh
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
RTTI=1 OPTIMISE=1 build_program "$built/edit" "$root/tools/edit"

tree="$work/system"
"$here/../compiler/tree.sh" "$tree" "$built/compiler/program.elf"
cp "$built/compiler/server.elf" "$tree/compiler-server"
mkdir -p "$tree"/{cells,os/shell,os/services,raster}
cp -r "$root"/{format,connection,library} "$tree/os"
cp "$root"/services/{files/files,console/terminal}.ghul "$tree/os/services"

# The library that makes the images that a line can show.
read_manifest "$root/library/pictures"
cp -r "${fetched_libraries[1]#*=}/src" "$tree/raster"
cp "$here/cells/steps.ghul" "$tree/os/shell"
cp "$here/cells/start.ghul" "$tree/cells"
find "$tree"/{os,raster} -type f ! -name '*.ghul' -delete
rm -rf "${tree:?}"/os/{format,connection}/tests
as --defsym PROGRAM=1 "$root/library/library.s" -o "$tree/parts/library.o"
as --defsym PROGRAM=1 "$root/library/keys/keys.s" -o "$tree/parts/keys.o"

cd "$tree"
# A program of its own, which `run` compiles: these, then -o, the program to make, and its sources.
{
    sed '/^--native-input$/,+1d' arguments | grep -v '\.ghul$'
    for file in parts/*.o; do printf '%s\n' --native-input "$file"; done
    echo --rtti-roots
    for name in format connection library services; do printf '%s\n' --library-source "$name@0.0.0=os/$name"; done
    printf '%s\n' --library-source "${fetched_libraries[1]%%=*}=raster"
    grep '\.ghul$' arguments
    find raster os/{format,connection,library,services} -name '*.ghul' | sort
} > program-arguments
cd - > /dev/null

as --defsym PROGRAM=1 "$root/machine/x86-64/session/session.s" -o "$tree/parts/session.o"

cd "$tree"
{
    # Only the first cell has the objects, and each is told where it goes. A line mostly runs once, and optimizing takes
    # much longer than that saves.
    sed -e '/^--native-input$/,+1d' -e '/^--x86-base$/,+1d' -e '/^--optimise$/{n;s/.*/0/}' arguments
    # As `ghul repl` has it: the errors in a form to read, the value of each line for later ones, and without a warning that is
    # for code that is to be kept.
    printf '%s\n' --rtti-roots --json-diagnostics --cell-value cell_value --suppress impure-function-argument
    for name in format connection library services shell; do printf '%s\n' --library-source "$name@0.0.0=os/$name"; done
    printf '%s\n' --library-source "${fetched_libraries[1]%%=*}=raster"
    find raster os/{format,connection,library,services,shell} -name '*.ghul' | sort
} > library-arguments
{ printf '%s\n' --cell-link 0 --x86-base "$PROGRAM_BASE"; cat library-arguments; } > server-arguments

# The program that the lines are loaded into, which is the first cell.
objects=()
for file in parts/*.o; do objects+=(--native-input "$file"); done
"$GHUL_COMPILER" @server-arguments "${objects[@]}" -o cells/start cells/start.ghul > "$built/start.log" 2>&1 || { cat "$built/start.log" >&2; exit 1; }
cd - > /dev/null

put() { "$root/files/image.sh" "$image" put "$@"; }

"$root/files/image.sh" "$image" make 16384
echo shell > "$work/start"
put start "$work/start"
put shell "$built/shell/program.elf"
put system "$tree"
mkdir "$work/tools"
cp "$built/edit/program.elf" "$work/tools/edit"

for file in "$@"; do
    if [[ "$file" == *.elf ]]; then cp "$file" "$work/tools/$(basename "$file" .elf)"; else put "$(basename "$file")" "$file"; fi
done

put tools "$work/tools"
