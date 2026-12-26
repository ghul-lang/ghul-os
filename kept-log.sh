#!/usr/bin/env bash
# Prints the log that the kernel leaves in memory when it restarts a PC. src/kernel_text.ghul describes it.
#
#   ./kept-log.sh <file>     a copy of the memory from address 0x200000000
#
# To read it, start Linux on the PC after the kernel has restarted it. Linux has to leave that memory alone, so its
# command line needs memmap=1M$0x200000000. Then copy the memory:
#
#   sudo dd if=/dev/mem of=<file> bs=1M skip=8192 count=1
set -euo pipefail

LENGTH=$((0x100000 - 16))

if [[ "$(head -c 8 "$1")" != ghul-log ]]; then
    echo "kept-log: there isn't a log in $1" >&2
    exit 1
fi

written="$(od -An -t u8 -j 8 -N 8 "$1" | tr -d ' ')"
end=$((written % LENGTH))

# If the text has gone round, the oldest of it is after the newest.
[[ "$written" -le "$LENGTH" ]] || tail -c +$((17 + end)) "$1"
tail -c +17 "$1" | head -c "$end" || true
