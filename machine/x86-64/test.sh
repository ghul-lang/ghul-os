#!/usr/bin/env bash
# Builds the test of how the kernel changes the size of the screen, with a simulated graphics card, as a Linux process, and runs it.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../../tools.sh"

out="${OUT:-$here/../../out/intel-screen}"
build_linux "$out/test" "$here/tests"
timeout "${TIMEOUT:-60}" "$out/test"
