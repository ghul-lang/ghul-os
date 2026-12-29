#!/usr/bin/env bash
# Builds the proxy and starts it on this computer, for a test. Prints its process ID, for the test to stop it with.
#
#   proxy/start.sh <directory> [<setting>...]
#                                 <directory>/network.txt is then the file `network` for the disk, which says where the proxy is.
#                                 <directory>/port has what the proxy writes. Each setting is a line for the proxy's settings
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

OUT="$1/proxy" "$here/build.sh" > "$1/proxy.log" 2>&1
rm -f "$1/port"
printf '%s\n' "listen 127.0.0.1:0" "${@:2}" > "$1/settings"
"$1/proxy/ghul-os-proxy" "$1/settings" > "$1/port" 2>> "$1/proxy.log" &
until [[ -s "$1/port" ]]; do
    kill -0 $! 2> /dev/null || exit 1
    sleep 0.1
done
printf 'address 10.0.2.15/24\ngateway 10.0.2.2\nproxy 10.0.2.2:%s\n' "$(sed -n '1s/^port //p' "$1/port")" > "$1/network.txt"
echo $!
