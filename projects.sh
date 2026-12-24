#!/usr/bin/env bash
# Type-checks every folder that has a ghul-project.json, with the sources the manifest names. An
# editor uses the manifests, and the build doesn't, so nothing else here finds a mistake in one.
#
#   GHUL_COMPILER   the native compiler (default: the newest ghul-cli has installed)
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ./tools.sh

work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT
failed=0

while read -r manifest; do
    folder="$(dirname "$manifest")"
    if ! (
        cd "$folder" &&
            ghul project response-file --target native --output "$work/options" --source-globs "$work/sources" &&
            shopt -s nullglob &&
            # Unquoted, because each line is a pattern.
            "$GHUL_COMPILER" "@$work/options" --type-check $(cat "$work/sources")
    ) > "$work/log" 2>&1; then
        echo "failed: $folder:"
        grep error "$work/log" || tail -5 "$work/log"
        failed=1
    fi
done < <(find . \( -name out -o -name '.?*' \) -prune -o -name ghul-project.json -print | sort)

exit $failed
