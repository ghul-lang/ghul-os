#!/usr/bin/env bash
# Builds the tests of the format as a Linux program, and runs them.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="${OUT:-$here/../out/format}"
mkdir -p "$out"
runtime="$(cd "$GHUL_RUNTIME" && pwd)"
export PATH="$(dirname "$GHUL_LLVM"):$PATH"
mapfile -t library < <(find "$runtime/ghul-core/src" "$runtime/ghul-runtime/src" -name '*.ghul' | sort)

# The format finds types, and adds to lists, by reflection.
"$GHUL_COMPILER" --target native --rtti --rtti-include Collections.LIST --optimise "${OPTIMISE:-0}" \
    --library-source "ghul-runtime@0.0.0=$runtime" "${library[@]}" "$here"/*.ghul "$here/tests/test.ghul" \
    -o "$out/test" > "$out/compile.log" 2>&1 || { cat "$out/compile.log" >&2; exit 1; }
timeout "${TIMEOUT:-60}" "$out/test"
