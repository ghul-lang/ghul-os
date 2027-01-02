#!/usr/bin/env bash
# Makes a disk image with the session manager, the shell, its tools, the examples, and everything that the system needs to compile what you type.
#
#   shell/system.sh <image> [<file>...]   puts each file or directory on the disk too, in the top directory
#
#   FREE   how many megabytes to leave free (default: 48)
#
# If the compiler isn't in $BUILT (default: out/compiler), this builds it first. That takes minutes, and 5 GB of
# memory. To start the system afterwards:
#   SERVICES="first display console disk files usb" PROGRAM=src RTTI=1 ./build.sh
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
for folder in "$here" "$root"/{session-manager,services/terminal} "$root"/{explorer,monitor,remote/viewer} "$root"/tools/{agent,edit,show}; do
    RTTI=1 OPTIMISE=1 build_program "$built/$(basename "$folder")" "$folder" &
    building+=($!)
done
for process in "${building[@]}"; do wait "$process"; done

tree="$work/system"
"$here/../compiler/tree.sh" "$tree" "$built/compiler/program.elf"
cp "$built/compiler/server.elf" "$tree/compiler-server"
strip "$tree/compiler" "$tree/compiler-server"
cp "$built/terminal/program.elf" "$tree/terminal"
cp "$built/session-manager/program.elf" "$tree/session-manager"
cp "$built/explorer/program.elf" "$tree/explorer"
cp "$built/monitor/program.elf" "$tree/monitor"
cp "$built/viewer/program.elf" "$tree/remote-viewer"
"$root/tools/agent/guides.sh" "$tree/guides"
mkdir -p "$tree"/{cells,os/shell,os/services}
cp -r "$root"/{format,connection,library,windows} "$tree/os"
cp "$root"/services/{files/files,console/terminal,display/areas,display/display,display/keys,network/proxy}.ghul "$root/requests/problem.ghul" "$tree/os/services"

# Add the libraries for images and windows, so that a line can show an image and a program can open a window. `options`
# has the compiler's arguments for them. The coding agent can read all of `reference`, so a library's README and examples
# are there too.
# A program that has to do something differently on this system can use @IF.ghul_os().
options=(--define ghul_os) folders=() fetched=()
for folder in "$root/windows" "$here"/libraries/*/; do
    read_manifest "$folder"
    fetched+=("${fetched_libraries[@]}")
done
for ((i = 0; i < ${#fetched[@]}; i++)); do
    value="${fetched[i + 1]:-}"
    case "${fetched[i]}" in
        --define) options+=(--define "$value") ;;
        --library-source)
            name="${value%%@*}"
            [[ ! -e "$tree/reference/$name" ]] || continue
            mkdir -p "$tree/reference/$name"
            cp -r "${value#*=}/src" "${value#*=}/README.md" "$tree/reference/$name"
            [[ ! -d "${value#*=}/examples" ]] || cp -r "${value#*=}/examples" "$tree/reference/$name"
            options+=(--library-source "${value%%=*}=reference/$name/src")
            folders+=("reference/$name/src") ;;
    esac
done
cp "$here"/cells/{steps,sessions}.ghul "$tree/os/shell"
# These are the libraries whose functions a line can use without a `use`. Each one's file `namespaces` has the namespaces that those are in.
# It is empty for the library `agent`, because only code from the coding agent uses that.
reported=()
for folder in "$here"/libraries/*/; do
    name="$(basename "$folder")"
    mkdir -p "$tree/os/libraries/$name"
    cp -r "$folder"/. "$tree/os/libraries/$name"
    while read -r namespace; do reported+=(--report-namespace "$namespace"); done < "$folder/namespaces"
done
cp "$here/cells/base_program.ghul" "$tree/cells"
find "$tree/os" "${folders[@]/#/$tree/}" -type f ! -name '*.ghul' -delete
# Leave out the example that draws with OpenGL, because this system doesn't have that.
rm -rf "$tree/reference/ghul-gui/examples/triangle" "$tree"/reference/*/examples/*/out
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
    for name in format connection library services windows; do printf '%s\n' --library-source "$name@0.0.0=os/$name"; done
    printf '%s\n' "${options[@]}"
    grep '\.ghul$' arguments
    find "${folders[@]}" os/{format,connection,library,services,windows} -name '*.ghul' | sort
} > program-arguments
# Code from the coding agent can also use the libraries `tools` and `agent`.
{
    for name in tools agent; do printf '%s\n' --library-source "shell-library-$name@0.0.0=os/libraries/$name"; done
    find os/libraries/{tools,agent} os/libraries/shell/{attributes,file_entry}.ghul -name '*.ghul' | sort
} > code-arguments
cd - > /dev/null

as --defsym PROGRAM=1 "$root/machine/x86-64/session/session.s" -o "$tree/parts/session.o"

cd "$tree"
{
    # Remove the arguments for the object files, because only the base program has those, and the address, because the
    # shell gives each line its own. Turn optimization off, because a line usually runs only once, and because the
    # functions that an exception went through would be missing from the list that the shell shows.
    sed -e '/^--native-input$/,+1d' -e '/^--x86-base$/,+1d' -e '/^--optimise$/{n;s/.*/0/}' arguments
    # Use the same options as `ghul repl`: write the errors as JSON, and keep the value of each line for later lines.
    # Turn off a warning that isn't useful for lines that you try out.
    printf '%s\n' --rtti-roots --json-diagnostics --cell-value cell_value --suppress impure-function-argument
    for name in format connection library services windows shell; do printf '%s\n' --library-source "$name@0.0.0=os/$name"; done
    for folder in os/libraries/*/; do printf '%s\n' --library-source "shell-library-$(basename "$folder")@0.0.0=${folder%/}"; done
    printf '%s\n' "${options[@]}"
    find "${folders[@]}" os/{format,connection,library,services,windows,shell,libraries} -name '*.ghul' | sort
} > library-arguments
# Every session runs in the same base program. The compiler that stays running reads what that defines only once, so each
# line has to have the same option.
{ printf '%s\n' --cell-link 0 --x86-base "$PROGRAM_BASE" --first-cell-symbols cells/base_program.symbols; cat library-arguments; } > server-arguments

# Compile the base program, which is the program that loads the lines. Optimize it, because the lines and the programs
# use its code of the libraries. The compiler also reports what the shell's libraries have, for the shell to read.
objects=()
for file in parts/*.o; do objects+=(--native-input "$file"); done
"$GHUL_COMPILER" @<(sed '/^--optimise$/{n;s/.*/1/}' server-arguments) "${objects[@]}" "${reported[@]}" -o cells/base_program cells/base_program.ghul > "$work/start.log" 2>&1 || { cat "$work/start.log" >&2; exit 1; }
mv cells/base_program.cells.json libraries.cells.json
cd - > /dev/null

put() { "$root/files/image.sh" "$image" put "$@"; }

printf '%s\n' system/session-manager restart > "$work/start"
echo "$SYSTEM_VERSION" > "$tree/version"

# List the functions that a line can use without a `use`, because a program can't have one of their names.
{
    printf '%s\n' write_line parse run dbl sgl
    find "$tree" -name '*.ghul' -exec awk '
        /^namespace / { is_default = $2 ~ /^Ghul\.(Pipes|Math|NumberTheory|Functional)$/ }
        is_default && /^    [a-z][a-z_0-9]*[[(]/ { sub(/[[(].*/, ""); print $1 }' {} +
} | sort -u > "$tree/default-names"
mkdir "$work/tools"
for tool in agent edit show; do cp "$built/$tool/program.elf" "$work/tools/$tool"; done

# Add the examples, without what a build on Linux makes.
cp -r "$root/examples" "$work/examples"
rm -rf "$work"/examples/{tests,*/out,*/tests/out}
# The shell reads the functions that call each example from its manifest.
find "$work/examples" -type f ! -name '*.ghul' ! -name ghul-project.json -delete

# In blocks of 4 KB, which no two files share.
used="$(find "$work" "$built/shell/program.elf" "$@" -printf '%s\n' | awk '{ blocks += int(($1 + 4095) / 4096) + 1 } END { print blocks }')"
"$root/files/image.sh" "$image" make $((used + ${FREE:-48} * 256))

put start "$work/start"
put shell "$built/shell/program.elf"
put system "$tree"
put tools "$work/tools"
put examples "$work/examples"
for file in "$@"; do put "$(basename "$file")" "$file"; done
