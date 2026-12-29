#!/usr/bin/env bash
# Puts what the coding agent tells the model about ghūl in a directory: a guide with examples, and the language's reference.
# Downloads them first if they aren't in out/fetched.
#
#   tools/agent/guides.sh <directory>
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fetched="$here/../../out/fetched"

# The commit of ghul-agent-guide, and the release of the compiler that the reference is from.
GUIDE=e4a9a49774cd5d88a441043cbc77e5af674fe746
REFERENCE=v97.26.0

# get <file> <url>
get() {
    [[ -s "$fetched/$1" ]] && return
    echo "fetching $1" >&2
    # Something else can be fetching the same file, so each has a temporary file of its own.
    local part
    part="$(mktemp "$fetched/$1.XXXXXX")"
    curl --silent --show-error --fail --location --retry 3 --output "$part" "$2" || { rm -f "$part"; return 1; }
    mv "$part" "$fetched/$1"
}

mkdir -p "$fetched" "$1"
get "examples-$GUIDE.md" "https://raw.githubusercontent.com/ghul-lang/ghul-agent-guide/$GUIDE/guide/examples.md"
get "language-$GUIDE.md" "https://raw.githubusercontent.com/ghul-lang/ghul-agent-guide/$GUIDE/guide/language.md"
get "reference-$REFERENCE.md" "https://raw.githubusercontent.com/ghul-lang/ghul/$REFERENCE/GHUL.md"

cp "$fetched/language-$GUIDE.md" "$1/language.md"
cp "$fetched/reference-$REFERENCE.md" "$1/reference.md"
# Leave out the examples that use .NET or connections, because those don't work here.
awk '/^## / { is_left_out = $2 ~ /^(97|98)-/ } !is_left_out' "$fetched/examples-$GUIDE.md" > "$1/examples.md"
