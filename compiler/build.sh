#!/usr/bin/env bash
# Builds the ghūl compiler as a program for the system, as <directory>/compiler/program.elf. Beside it, this makes
# server.elf, for a compiler that stays running. It is the same, except for how its heap grows.
#
# This takes minutes and about 5 GB of memory. If the compiler is already there, and from the same version and files, this
# doesn't build it again.
#
#   compiler/build.sh <directory>
#
#   GHUL_SOURCE   a checkout of the compiler (default: this fetches the source of the release that
#                 $GHUL_COMPILER is)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="$1"

# If two tests build it at once, the second one waits, and then doesn't have to.
mkdir -p "$out"
exec 9> "$out/lock"
flock 9

if [[ -n "${GHUL_SOURCE:-}" ]]; then
    from="$GHUL_SOURCE"
else
    # Use the same version as $GHUL_COMPILER, because the tests compare the output of the two compilers.
    from="$("$GHUL_COMPILER" | sed -n "s/^ghūl \([0-9.]*\)$/\1/p")"
    [[ -n "$from" ]] || { echo "$GHUL_COMPILER isn't a release, so set GHUL_SOURCE to the source that it was built from" >&2; exit 1; }
fi

# What is compiled into it from here.
own=("$root"/library/*.{ghul,s} "$here"/server.{ghul,s} "$root"/services/{files/files,console/terminal}.ghul "$root/shell/questions.ghul")
# These are in every program. The rest of what build_program adds rarely changes.
shared=("$root"/{common,program}/*.ghul)
sum="$({ echo "$RUNTIME_VERSION"; cat "$here/build.sh" "${own[@]}" "${shared[@]}"; } | sha256sum)"

if [[ ! -e "$out/compiler/program.elf" || "$(cat "$out/compiler/from" 2> /dev/null)" != "$from" || "$(cat "$out/compiler/from-files" 2> /dev/null)" != "$sum" ]]; then
    [[ -n "${GHUL_SOURCE:-}" ]] || GHUL_SOURCE="$(fetched ghul "$from")"
    "$GHUL_SOURCE/build/llvm-self-sources.sh" "$out/lists" "$GHUL_RUNTIME"

    echo "building the compiler"
    # Collecting before the compiler has used most of its memory would waste time. It builds itself in less than 1 GB.
    HEAP_PERCENT=85 MAX_HEAP_MB=980 RTTI=1 OPTIMISE=1 build_program "$out/compiler" "${own[@]}" \
        --underscore-access legacy "@$out/lists/sources.rsp"
    echo "$from" > "$out/compiler/from"
    echo "$sum" > "$out/compiler/from-files"
fi

# This compiler rolls back to a checkpoint after each program that it compiles. Between the checkpoint and the rollback,
# there are two copies of each page of the heap that it writes to. It writes to most of them, because it uses the free
# memory in the heap first. So its heap is kept small until the checkpoint, however much memory it can have.
if [[ ! "$out/compiler/server.elf" -nt "$out/compiler/program.elf" ]]; then
    as --defsym PROGRAM=1 --defsym COLLECT_EVERY=0 --defsym HEAP_MB=300 --defsym STAYS=1 \
        "$root/machine/x86-64/common/runtime.s" -o "$out/compiler/server-runtime.o"
    "$GHUL_LINK" --base "$PROGRAM_BASE" -o "$out/compiler/linking.elf" \
        "$out"/compiler/{device,library,server-runtime,server,start,program}.o
    mv "$out/compiler/linking.elf" "$out/compiler/server.elf"
fi
