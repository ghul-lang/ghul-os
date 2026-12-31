#!/usr/bin/env bash
# Builds the file server and starts it on this computer, for a test. Prints the process ID of what looks after it, for the test to stop.
#
#   file-server/start.sh <directory>    serves <directory>/served, with a new key, and adds the server to <directory>/network.txt
#
# A test on ghul-os can write these files in the directory that is served:
#   test-restart   stops the server, and starts it again after 5 seconds
#   test-change    adds a line to the file that the text names, as another program on this computer could
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="$(cd "$1" && pwd)"

OUT="$out/file-server" "$here/build.sh" > "$out/file-server.log" 2>&1
rm -f "$out/file-server-port" "$out/file-server-key"
"$out/file-server/ghul-os-file-server" --make-key "$out/file-server-key" >> "$out/file-server.log"

# serve <port>: starts the server.
serve() {
    printf 'listen 127.0.0.1:%s\nallow 127.0.0.1\ndirectory %s\nkey %s\n' "$1" "$out/served" "$out/file-server-key" > "$out/file-server-settings"
    "$out/file-server/ghul-os-file-server" "$out/file-server-settings" > "$out/file-server-port" 2>> "$out/file-server.log" &
    server=$!
    until [[ -s "$out/file-server-port" ]]; do
        kill -0 "$server" 2> /dev/null || exit 1
        sleep 0.1
    done
}

# look_after <port>: does what the files ask for.
look_after() {
    trap 'kill "$server"; exit' TERM
    while sleep 0.2; do
        if [[ -s "$out/served/test-restart" ]]; then
            # The server might not have answered the program that wrote the file yet.
            sleep 0.5
            rm "$out/served/test-restart"
            kill "$server"
            sleep 5
            : > "$out/file-server-port"
            serve "$1"
        elif [[ -s "$out/served/test-change" ]]; then
            echo "from this computer" >> "$out/served/$(cat "$out/served/test-change")"
            rm "$out/served/test-change"
        fi
    done
}

{
    serve 0
    look_after "$(sed -n '1s/^port //p' "$out/file-server-port")"
} > /dev/null 2>> "$out/file-server.log" &
all=$!

until [[ -s "$out/file-server-port" ]]; do
    kill -0 "$all" 2> /dev/null || exit 1
    sleep 0.1
done
printf 'file-server 10.0.2.2:%s\nfile-server-key %s\n' "$(sed -n '1s/^port //p' "$out/file-server-port")" "$(cat "$out/file-server-key")" >> "$out/network.txt"
echo "$all"
