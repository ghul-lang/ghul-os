#!/usr/bin/env bash
# Builds the program that turns the proxy's recordings into Markdown, out/proxy/ghul-os-transcripts.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="${OUT:-$here/../../out/proxy}"

mkdir -p "$out"
(cd "$here" && ghul build --target native)
cp --remove-destination "$here/out/native/ghul-os-transcripts" "$out/ghul-os-transcripts"
