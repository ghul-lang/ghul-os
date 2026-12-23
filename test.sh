#!/usr/bin/env bash
# Builds the kernel, boots it in QEMU and checks that it prints its line and stops.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
expected='hello from ghūl'

"$here/build.sh" || exit 1

serial="$("$here/run.sh")"
status=$?

# The firmware writes to the same port first, and lines there end with a return.
if [[ $status != 0 ]] || ! tr -d '\r' <<< "$serial" | grep -qxF "$expected"; then
    echo "test: failed (status $status); the serial port had:" >&2
    cat -v <<< "$serial" >&2
    exit 1
fi

echo "test: passed: $expected"
