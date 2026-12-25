#!/usr/bin/env bash
# Builds the tests of the line that is typed at the console, and of what the screen shows, as a Linux
# program, and runs them.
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

"$GHUL_COMPILER" --target native --optimise "${OPTIMISE:-0}" \
    --library-source "ghul-runtime@0.0.0=$runtime" "${library[@]}" "${sources[@]}" \
    -o "$out/test" > "$out/compile.log" 2>&1 || { cat "$out/compile.log" >&2; exit 1; }

# It reads one of the fonts.
cd "$here/../.."
timeout "${TIMEOUT:-60}" "$out/test"
