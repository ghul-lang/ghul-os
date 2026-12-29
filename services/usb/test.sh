#!/usr/bin/env bash
# Runs the tests of finding a file on a USB stick, on Linux. The same program makes images of sticks for ../../test.sh.
#
#   services/usb/test.sh                        runs the tests
#   services/usb/test.sh make <image> <file> [<settings> [<devices>]]
#                                               makes an image of a stick with that file on it as ghul-os.files, and the
#                                               second one as ghul-os.network, and the third as ghul-os.settings
#   services/usb/test.sh get <image> <file>     copies that file out
#   services/usb/test.sh put <image> <file>     writes the file back to the same places. It has to have the same length
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../../tools.sh"

out="${OUT:-$here/../../out/usb}"
mkdir -p "$out"
build_linux "$out/fat" "$here/tests"
timeout "${TIMEOUT:-60}" "$out/fat" "$@"
