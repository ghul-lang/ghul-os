#!/usr/bin/env bash
# Builds the tests of the examples as a Linux program, and runs them. They don't need a display.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="${OUT:-$here/../out/examples}"
build_linux "$out/test" "$here/tests"
timeout "${TIMEOUT:-60}" "$out/test"

# Some of the programs have tests of their own.
for tests in "$here"/*/tests; do (cd "$tests" && timeout 300 ghul test); done
