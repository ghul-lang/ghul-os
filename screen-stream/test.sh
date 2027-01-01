#!/usr/bin/env bash
# Builds the tests of the screen recording's format as a Linux program, and runs them.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="${OUT:-$here/../out/screen-stream}"
build_linux "$out/test" "$here/tests"
timeout "${TIMEOUT:-60}" "$out/test"
