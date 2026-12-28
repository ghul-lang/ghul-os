#!/usr/bin/env bash
# Starts the shell on the system, types lines of ghūl, and checks what it shows.
#
# ../test.sh doesn't run this test, because it needs the compiler as a program for the system, and building that takes
# minutes and 5 GB of memory. If the compiler is already in $BUILT (default: ../out/compiler), it isn't built again.
# The rest takes about 2 minutes with KVM=1, and much longer without.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"
out="${OUT:-$root/out/shell}"
mkdir -p "$out"

# Start the proxy on this computer. The disk has a file that says where it is.
proxy="$("$root/proxy/start.sh" "$out")" || { tail -5 "$out/proxy.log"; exit 1; }
trap 'kill "$proxy"' EXIT
mkdir -p "$out/for-disk"
cp "$out/network.txt" "$out/for-disk/network"

"$here/system.sh" "$out/disk.img" "$out/for-disk/network" "$root/tests/shell/notes.txt" "$root/tests/shell/programs" > "$out/system.log" 2>&1 || { tail -5 "$out/system.log"; exit 1; }

OUT="$out" PROGRAM="$root/src" RTTI=1 SERVICES="first display console disk files network" \
    "$root/build.sh" > "$out/build.log" 2>&1 || { tail -5 "$out/build.log"; exit 1; }

# run.sh writes the whole output to `serial`. Compare only the lines that are left on the terminal, not each step of
# the typing.
OUT="$out" DISK="$out/disk.img" MEMORY=3072 NETWORK=user TYPE="$root/tests/shell/lines-typed" TIMEOUT="${TIMEOUT:-900}" "$root/run.sh" > "$out/log" 2>&1 || true

tr -d '\r' < "$out/log" | grep -xF "starting: ghūl OS $SYSTEM_VERSION" > /dev/null || { echo "failed: shell/test.sh: the kernel didn't show its version"; exit 1; }

# A line in the last shell's window sends a request.
grep -x '.* echo: 13 bytes' "$out/port" > /dev/null || { echo "failed: shell/test.sh: the shell in a window can't use the proxy"; exit 1; }

# list_processes: replaces what is different each time in the lines of `processes()`. It sorts the processes by name, leaves out those that aren't always
# there, and replaces the times and the sizes of the totals.
list_processes() {
    awk '
        / (service|program) +[0-9.]+% / {
            name = $2 " " $3
            if (name ~ /^(first|display|disk|files) service$/ || name ~ /^(shell|session) program$/) seen[name] = 1
            listing = 1
            next
        }
        listing && /^$/ {
            count = split("disk service,display service,files service,first service,session program,shell program", names, ",")
            for (i = 1; i <= count; i++) if (names[i] in seen) print "N " names[i]
            split("", seen); listing = 0
        }
        /^     (kernel|shared|free|total) .* MB/ { sub(/ .*[0-9.]+ MB/, "     " $1 " #"); gsub(/  +1 proc/, " 1 proc") }
        { print }'
}

# check_lines <log> <expected>: compares the lines that are left on the terminal. It leaves out the reports of compilers that
# ran out of memory because of other programs, because there can be one or two of them each time.
check_lines() {
    LC_ALL=C awk -f "$here/shown.awk" "$1" | sed -e '1,/^BdsDxe: starting/d' -e '/ program+0x/d' -e '/^starting: /d' |
        list_processes |
        sed -z 's/\n\?\nprocess terminated: out of memory\n  [0-9]* bytes were asked for, and other programs are using the memory//g' > "$1.shown"
    diff <(sed "s/VERSION$/$SYSTEM_VERSION/" "$root/tests/shell/$2") "$1.shown" || { echo "failed: shell/test.sh: $2"; exit 1; }
}

check_lines "$out/log" lines-expected
(cd "$out" && sha256sum --check --quiet "$root/tests/shell/lines-pictures") || {
    echo "failed: shell/test.sh: a screenshot has changed. Look at those in $out, and if they are right, put their sums in tests/shell/lines-pictures"
    exit 1
}
"$root/files/image.sh" "$out/disk.img" check

# Without a screen, a program that runs beside the shell writes above the line that is being typed.
OUT="$out" DISK="$out/disk.img" MEMORY=3072 NO_SCREEN=1 NETWORK=user TYPE="$root/tests/shell/lines-typed-without-screen" TIMEOUT="${TIMEOUT:-900}" "$root/run.sh" > "$out/log-without-screen" 2>&1 || true
check_lines "$out/log-without-screen" lines-expected-without-screen
"$root/files/image.sh" "$out/disk.img" check
echo "passed: shell/test.sh"
