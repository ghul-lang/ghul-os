#!/usr/bin/env bash
# Builds the proxy as a Linux program, out/proxy/ghul-os-proxy.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

build_linux "${OUT:-$here/../out/proxy}/ghul-os-proxy" "$here"
