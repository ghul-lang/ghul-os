#!/usr/bin/env bash
# Builds the ghūl compiler as a program for the system, in <directory>/compiler/program.elf. That takes minutes
# and 8 GB of memory, so it isn't built again if it is there. Beside it is server.elf, which is the same but for its heap,
# for a compiler that stays running.
#
#   compiler/build.sh <directory>
#
#   GHUL_SOURCE   a checkout of the compiler (default: the release below, fetched)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

SOURCE_VERSION=97.18.0

out="$1"

if [[ ! -e "$out/compiler/program.elf" ]]; then
    [[ -n "${GHUL_SOURCE:-}" ]] || GHUL_SOURCE="$(fetched ghul "$SOURCE_VERSION")"
    "$GHUL_SOURCE/build/llvm-self-sources.sh" "$out/lists" "$GHUL_RUNTIME"

    echo "building the compiler"
    # It ends soon, so collecting before it has used most of its memory is time lost.
    HEAP_PERCENT=66 RTTI=1 OPTIMISE=1 build_program "$out/compiler" "$root"/library/*.{ghul,s} "$here"/server.{ghul,s} "$root"/services/{files/files,console/terminal}.ghul \
        --underscore-access legacy "@$out/lists/sources.rsp"
fi

# This goes back to how it was after each program. Until then each page of its heap that it writes to is there twice, and
# collecting writes to nearly all of them. So its heap stays small before that, and can then grow without being collected.
if [[ ! "$out/compiler/server.elf" -nt "$out/compiler/program.elf" ]]; then
    as --defsym PROGRAM=1 --defsym COLLECT_EVERY=0 --defsym HEAP_PERCENT=30 --defsym STAYS=1 \
        "$root/machine/x86-64/common/runtime.s" -o "$out/compiler/server-runtime.o"
    "$GHUL_LINK" --base "$PROGRAM_BASE" -o "$out/compiler/server.elf" \
        "$out"/compiler/{device,library,server-runtime,server,start,program}.o
fi
