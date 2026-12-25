#!/usr/bin/env bash
# Builds the ghūl compiler as a program for the system, in <directory>/compiler/program.elf. That takes minutes
# and about 5 GB of memory, so it isn't built again if it is there already, from the same source. Beside it is server.elf,
# which is the same but for its heap, for a compiler that stays running.
#
#   compiler/build.sh <directory>
#
#   GHUL_SOURCE   a checkout of the compiler (default: the release that $GHUL_COMPILER is, fetched)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="$1"

if [[ -n "${GHUL_SOURCE:-}" ]]; then
    from="$GHUL_SOURCE"
else
    # The same version, because the tests compare what the two compilers make.
    from="$("$GHUL_COMPILER" | sed -n "s/^ghūl \([0-9.]*\)$/\1/p")"
    [[ -n "$from" ]] || { echo "$GHUL_COMPILER isn't a release, so set GHUL_SOURCE to the source that it was built from" >&2; exit 1; }
fi

if [[ ! -e "$out/compiler/program.elf" || "$(cat "$out/compiler/from" 2> /dev/null)" != "$from" ]]; then
    [[ -n "${GHUL_SOURCE:-}" ]] || GHUL_SOURCE="$(fetched ghul "$from")"
    "$GHUL_SOURCE/build/llvm-self-sources.sh" "$out/lists" "$GHUL_RUNTIME"

    echo "building the compiler"
    # It ends soon, so collecting before it has used most of its memory is time lost.
    HEAP_PERCENT=66 RTTI=1 OPTIMISE=1 build_program "$out/compiler" "$root"/library/*.{ghul,s} "$here"/server.{ghul,s} "$root"/services/{files/files,console/terminal}.ghul \
        --underscore-access legacy "@$out/lists/sources.rsp"
    echo "$from" > "$out/compiler/from"
fi

# This goes back to how it was after each program. Until then each page of its heap that it writes to is there twice, and
# collecting writes to nearly all of them. So its heap stays small before that, and can then grow without being collected.
if [[ ! "$out/compiler/server.elf" -nt "$out/compiler/program.elf" ]]; then
    as --defsym PROGRAM=1 --defsym COLLECT_EVERY=0 --defsym HEAP_PERCENT=30 --defsym STAYS=1 \
        "$root/machine/x86-64/common/runtime.s" -o "$out/compiler/server-runtime.o"
    "$GHUL_LINK" --base "$PROGRAM_BASE" -o "$out/compiler/server.elf" \
        "$out"/compiler/{device,library,server-runtime,server,start,program}.o
fi
