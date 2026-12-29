#!/usr/bin/env bash
# Builds the tests of the file server as a Linux program, and runs them. Then stops it at each step of writing a file, and checks that the
# file is whole.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

out="${OUT:-$here/../out/file-server-tests}"
mkdir -p "$out/files"
out="$(cd "$out" && pwd)"
build_linux "$out/test" "$here/tests"
timeout "${TIMEOUT:-60}" "$out/test" "$out/files" | tee "$out/written"

file="$out/files/served/stopped.txt" step=0 status=9
while [[ "$status" == 9 ]]; do
    step=$((step + 1)) status=0
    printf 'the old text' > "$file"
    timeout 20 "$out/test" "$out/files" "$step" || status=$?
    [[ "$(cat "$file")" == @(the old text|the new text) ]] || { echo "failed: stopped at step $step, the file is damaged"; exit 1; }
done
[[ "$status" == 0 && "$step" == 6 && "$(cat "$file")" == 'the new text' ]] || { echo "failed: step $step ended with status $status"; exit 1; }
[[ ! -e "$out/files/served/.ghul-os-part" ]] || { echo "failed: a part is left after a write that worked"; exit 1; }
