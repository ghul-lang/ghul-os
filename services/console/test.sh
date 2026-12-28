#!/usr/bin/env bash
# Builds the console's tests as a process for Linux, and runs them. They test typing a line, and what the screen
# shows.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../../tools.sh"

out="${OUT:-$here/../../out/console-tests}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
read_manifest "$here/tests"
runtime="$(cd "$GHUL_RUNTIME" && pwd)"
export PATH="$(dirname "$GHUL_LLVM"):$PATH"
mapfile -t library < <(find "$runtime/ghul-core/src" "$runtime/ghul-runtime/src" -name '*.ghul' | sort)

as --defsym SCREEN_COPY=0 --defsym TIME_COPIES=0 "$here/../display/copy.s" -o "$out/copy.o"

"$GHUL_COMPILER" --target native --optimise "${OPTIMISE:-0}" \
    --library-source "ghul-runtime@0.0.0=$runtime" "${library[@]}" "${sources[@]}" --native-input "$out/copy.o" \
    -o "$out/test" > "$out/compile.log" 2>&1 || { cat "$out/compile.log" >&2; exit 1; }

# The tests read one of the font files.
cd "$here/../.."
timeout "${TIMEOUT:-60}" "$out/test"
