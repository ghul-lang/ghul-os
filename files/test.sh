#!/usr/bin/env bash
# Builds the tests of files on a disk as a Linux program, and runs them.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="${OUT:-$here/../out/files}"
build_linux "$out/test" "$here"/*.ghul "$here/tests/test.ghul"
timeout "${TIMEOUT:-60}" "$out/test"
