#!/usr/bin/env bash
# Makes a disk image with the shell, its tools, and everything that the system needs to compile what you type.
#
#   shell/system.sh <image> [<file>...]   puts each file or directory on the disk too: in `tools` if its name ends
#                                         with .elf, and otherwise in the top directory
#
#   FREE   how many megabytes to leave free (default: 48)
#
# If the compiler isn't in $BUILT (default: out/compiler), this builds it first. That takes minutes, and 5 GB of
# memory. To start the system afterwards:
#   SERVICES="first display console disk files" PROGRAM=src RTTI=1 ./build.sh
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
building=()
for folder in "$here" "$root"/tools/{edit,list,show}; do
    RTTI=1 OPTIMISE=1 build_program "$built/$(basename "$folder")" "$folder" &
    building+=($!)
done
for process in "${building[@]}"; do wait "$process"; done

tree="$work/system"
"$here/../compiler/tree.sh" "$tree" "$built/compiler/program.elf"
cp "$built/compiler/server.elf" "$tree/compiler-server"
strip "$tree/compiler" "$tree/compiler-server"
mkdir -p "$tree"/{cells,os/shell,os/services,raster}
cp -r "$root"/{format,connection,library} "$tree/os"
cp "$root"/services/{files/files,console/terminal}.ghul "$tree/os/services"

# Add the library for images, so that a line can make one and show it.
read_manifest "$root/library/pictures"
cp -r "${fetched_libraries[1]#*=}/src" "$tree/raster"
cp "$here"/cells/{steps,sessions}.ghul "$tree/os/shell"
cp "$here/cells/start.ghul" "$tree/cells"
find "$tree"/{os,raster} -type f ! -name '*.ghul' -delete
rm -rf "${tree:?}"/os/{format,connection}/tests
as --defsym PROGRAM=1 "$root/library/library.s" -o "$tree/parts/library.o"
as --defsym PROGRAM=1 "$root/library/keys/keys.s" -o "$tree/parts/keys.o"

cd "$tree"
# Write the compiler's arguments for a program that `run` compiles. The shell adds -o, the name of the program and its
# sources.
{
    sed '/^--native-input$/,+1d' arguments | grep -v '\.ghul$'
    for file in parts/*.o; do printf '%s\n' --native-input "$file"; done
    printf '%s\n' --rtti-roots --suppress impure-function-argument
    for name in format connection library services; do printf '%s\n' --library-source "$name@0.0.0=os/$name"; done
    printf '%s\n' --library-source "${fetched_libraries[1]%%=*}=raster"
    grep '\.ghul$' arguments
    find raster os/{format,connection,library,services} -name '*.ghul' | sort
} > program-arguments
cd - > /dev/null

as --defsym PROGRAM=1 "$root/machine/x86-64/session/session.s" -o "$tree/parts/session.o"

cd "$tree"
{
    # Remove the arguments for the object files, because only the first cell has those, and the address, because the
    # shell gives each line its own. Turn optimization off, because a line usually runs only once, and because the
    # functions that an exception went through would be missing from the list that the shell shows.
    sed -e '/^--native-input$/,+1d' -e '/^--x86-base$/,+1d' -e '/^--optimise$/{n;s/.*/0/}' arguments
    # Use the same options as `ghul repl`: write the errors as JSON, and keep the value of each line for later lines.
    # Turn off a warning that isn't useful for lines that you try out.
    printf '%s\n' --rtti-roots --json-diagnostics --cell-value cell_value --suppress impure-function-argument
    for name in format connection library services shell; do printf '%s\n' --library-source "$name@0.0.0=os/$name"; done
    printf '%s\n' --library-source "${fetched_libraries[1]%%=*}=raster"
    find raster os/{format,connection,library,services,shell} -name '*.ghul' | sort
} > library-arguments
{ printf '%s\n' --cell-link 0 --x86-base "$PROGRAM_BASE"; cat library-arguments; } > server-arguments

# Compile the first cell, which is the program that loads the lines. Optimize it, because the lines and the programs
# use its code of the libraries.
objects=()
for file in parts/*.o; do objects+=(--native-input "$file"); done
"$GHUL_COMPILER" @<(sed '/^--optimise$/{n;s/.*/1/}' server-arguments) "${objects[@]}" -o cells/start cells/start.ghul > "$built/start.log" 2>&1 || { cat "$built/start.log" >&2; exit 1; }
cd - > /dev/null

put() { "$root/files/image.sh" "$image" put "$@"; }

echo shell > "$work/start"
mkdir "$work/tools"
for tool in edit list show; do cp "$built/$tool/program.elf" "$work/tools/$tool"; done

others=()
for file in "$@"; do
    if [[ "$file" == *.elf ]]; then cp "$file" "$work/tools/$(basename "$file" .elf)"; else others+=("$file"); fi
done

# In blocks of 4 KB, which no two files share.
used="$(find "$work" "$built/shell/program.elf" "${others[@]}" -printf '%s\n' | awk '{ blocks += int(($1 + 4095) / 4096) + 1 } END { print blocks }')"
"$root/files/image.sh" "$image" make $((used + ${FREE:-48} * 256))

put start "$work/start"
put shell "$built/shell/program.elf"
put system "$tree"
put tools "$work/tools"
for file in "${others[@]}"; do put "$(basename "$file")" "$file"; done
