#!/usr/bin/env bash
# Tests the proxy with a simulated service on this computer. Nothing here uses the internet.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="${OUT:-$here/../out/proxy-tests}"
mkdir -p "$out"

(cd "$here/tests" && ghul build --target native)
timeout "${TIMEOUT:-100}" "$here/tests/out/native/ghul-os-proxy-tests" "$out" | tee "$out/written"

# The program uses this as the key. What the proxy writes mustn't have it, or anything from a request or a reply.
if grep -E 'a-secret-key|the-body-of' "$out/written"; then
    echo "failed: proxy/test.sh: the proxy wrote something secret"
    exit 1
fi

OUT="$out/transcripts" "$here/transcripts/test.sh"
