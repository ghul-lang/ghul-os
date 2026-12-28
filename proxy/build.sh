#!/usr/bin/env bash
# Builds the proxy as a Linux program, out/proxy/ghul-os-proxy. It uses libcurl, so this uses `ghul build`, which links that.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="${OUT:-$here/../out/proxy}"

mkdir -p "$out"
# Two tests can build this at the same time.
(
    flock 9
    cd "$here"
    ghul build --target native
    cp --remove-destination out/native/ghul-os-proxy "$out/ghul-os-proxy"
) 9> "$here/../out/proxy.lock"
