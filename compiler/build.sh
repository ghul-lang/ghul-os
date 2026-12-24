#!/usr/bin/env bash
# Builds the ghūl compiler and ghul-link as programs for the system, in <directory>/compiler/program.elf and
# <directory>/link/program.elf. The compiler takes minutes and 8 GB of memory, so it isn't built again if it is
# there.
#
#   compiler/build.sh <directory>
#
#   GHUL_SOURCE   a checkout of the compiler (default: the release below, fetched)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

SOURCE_VERSION=97.16.0

out="$1"

if [[ ! -e "$out/compiler/program.elf" ]]; then
    [[ -n "${GHUL_SOURCE:-}" ]] || GHUL_SOURCE="$(fetched ghul "$SOURCE_VERSION")"
    "$GHUL_SOURCE/build/llvm-self-sources.sh" "$out/lists" "$GHUL_RUNTIME"

    echo "building the compiler"
    RTTI=1 OPTIMISE=1 build_program "$out/compiler" "$root"/library/*.{ghul,s} "$root/services/files/files.ghul" \
        --underscore-access legacy "@$out/lists/sources.rsp"
fi

link="$(cd "$(dirname "$GHUL_LINK")/../../.." && pwd)"
RTTI=1 build_program "$out/link" "$link"/{src,command}/*.ghul "$root"/library/*.{ghul,s} "$root/services/files/files.ghul"
