#!/usr/bin/env bash
# Builds the file server as a Linux program, out/file-server/ghul-os-file-server.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

build_linux "${OUT:-$here/../out/file-server}/ghul-os-file-server" "$here"
