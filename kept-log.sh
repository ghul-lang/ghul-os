#!/usr/bin/env bash
# Prints the log that the kernel leaves in memory when it restarts a PC. src/kernel_text.ghul describes it.
#
#   ./kept-log.sh <file>     a copy of the 1 MB of memory from address 0x200000000
#
# To read it, start Linux on the PC after the kernel has restarted it. Linux has to leave that memory alone, so its
# command line needs memmap=1M$0x200000000. Then copy the memory:
#
#   sudo dd if=/dev/mem of=<file> bs=1M skip=8192 count=1
#
# It first writes when that kernel started, to standard error, as the log could be from an earlier start. If the log
# changed after the kernel wrote it, this prints what there is and exits with status 2.
set -euo pipefail

HEADER=32
LENGTH=$((0x100000 - HEADER))

if [[ "$(head -c 8 "$1" | tr -d '\0')" != ghul-log ]]; then
    echo "kept-log: there isn't a log in $1" >&2
    exit 1
fi

read -r written sum started < <(od -An -v -w24 -t u8 -j 8 -N 24 "$1")

# Prints the text. If it has gone round, the oldest of it is after the newest.
text() {
    if (( written > LENGTH )); then
        tail -c +$((HEADER + 1 + written % LENGTH)) "$1"
        tail -c +$((HEADER + 1)) "$1" | head -c $((written % LENGTH)) || true
    else
        tail -c +$((HEADER + 1)) "$1" | head -c "$written" || true
    fi
}

if (( started == 0 )); then
    echo "kept-log: the kernel stopped before it read the date" >&2
else
    echo "kept-log: the kernel started at $(date -u -d "@$started" '+%Y-%m-%d %H:%M:%S') by the PC's clock" >&2
fi

text "$1"

if [[ "$(text "$1" | od -An -v -w1 -t u1 | awk '{ sum += $1 } END { printf "%d", sum }')" != "$sum" ]]; then
    echo "kept-log: the memory changed after the kernel wrote this" >&2
    exit 2
fi
