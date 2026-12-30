#!/usr/bin/env bash
# Tests the program that turns the proxy's recordings into Markdown: what it writes for tests/recordings has to be the same as tests/expected.
# WRITE=1 writes tests/expected instead.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="${OUT:-$here/../../out/transcripts-test}"

OUT="$out" "$here/build.sh"
rm -rf "${out:?}/written"

"$out/ghul-os-transcripts" "$here/tests/recordings" "$out/written" > "$out/log"
sed "s#^.*/##" "$out/log" > "$out/written/log"

if [[ "${WRITE:-0}" == 1 ]]; then
    rm -rf "$here/tests/expected"
    cp -r "$out/written" "$here/tests/expected"
fi

diff -r "$here/tests/expected" "$out/written"

if [[ -n "$(find "$out/written" ! -name log -perm /077)" ]]; then
    echo "failed: proxy/transcripts/test.sh: other users can read what this writes"
    exit 1
fi

echo "passed: proxy/transcripts/test.sh"
