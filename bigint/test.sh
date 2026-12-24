#!/usr/bin/env bash
# Builds the tests of the arithmetic as a Linux program, and runs them.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="${OUT:-$here/../out/bigint}"
build_linux "$out/test" "$here/number.ghul" "$here/tests/test.ghul"
timeout "${TIMEOUT:-60}" "$out/test"
