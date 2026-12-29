#!/usr/bin/env bash
# Builds the tests of the mount as a Linux program, and runs them.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../../tools.sh"

out="${OUT:-$here/../../out/mount-tests}"
build_linux "$out/test" "$here/tests"
timeout "${TIMEOUT:-60}" "$out/test" "$out/files" > "$out/written" 2>&1 || { grep -v '^[0-9][0-9]:[0-9]' "$out/written"; exit 1; }
tail -1 "$out/written"
