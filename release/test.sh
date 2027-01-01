#!/usr/bin/env bash
# Checks an archive that pack.sh made: unpacks it, starts the system without a window, runs one of the Rosetta Code programs,
# shows pictures, and shuts the system down.
#
#   release/test.sh <archive.tar.xz>
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

work="$(mktemp -d)"
trap 'rm -rf "${work:?}"' EXIT
tar -C "$work" -xf "$1"
: > "$work/log"

has_services "$work/ghul-os/esp/EFI/BOOT/BOOTX64.EFI" $RELEASE_SERVICES || { echo "failed: release/test.sh" >&2; exit 1; }

# wait_for <text>: waits until the text is there, after the place where this found the last one. It gives up if the system has
# stopped.
at=0
wait_for() {
    local found=
    while [[ -z "$found" ]]; do
        [[ ! -e "$work/stopped" ]] || return 1
        sleep 0.2
        found="$(tail -c +$((at + 1)) "$work/log" | LC_ALL=C grep -aobF -m1 -e "$1" | head -1)" || true
    done
    at=$((at + ${found%%:*} + ${#1}))
}

status=0
{
    wait_for "1> "; printf 'let n = 6 * 7\r'
    wait_for "2> "; printf 'run("rosetta/fizzbuzz")\r'
    wait_for "FizzBuzz"
    wait_for "3> "; printf 'show(Raster.IMAGE(20, 10)); show(Raster.IMAGE(30, 10))\r'
    wait_for "[a picture, 30 by 10]"
    wait_for "4> "; printf 'exit()\r'
    # Keep the input open until the machine stops.
    while [[ ! -e "$work/stopped" ]]; do sleep 0.2; done
} | { timeout --foreground "${TIMEOUT:-300}" env -u SCREEN -u DISPLAY -u WAYLAND_DISPLAY "$work/ghul-os/start.sh" || echo "$?" > "$work/status"; touch "$work/stopped"; } > "$work/log" 2>&1 || status=$?

[[ ! -e "$work/status" ]] || status="$(cat "$work/status")"
if [[ $status != 0 ]] || ! grep -aq "session-manager exited with status 0" "$work/log"; then
    tail -20 "$work/log" >&2
    echo "failed: release/test.sh, with status $status" >&2
    exit 1
fi

# The console says how to get a screen after the first picture, and not after the second.
if [[ "$(grep -ac "There isn't a screen" "$work/log")" != 1 ]]; then
    echo "failed: release/test.sh: the log doesn't have the line about the screen once" >&2
    exit 1
fi
echo "passed: release/test.sh"
