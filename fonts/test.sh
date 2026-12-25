#!/usr/bin/env bash
# Builds the tests of the fonts as a Linux program, and runs them.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="${OUT:-$here/../out/fonts}"
build_linux "$out/test" "$here/tests"
timeout "${TIMEOUT:-60}" "$out/test" "$here"
