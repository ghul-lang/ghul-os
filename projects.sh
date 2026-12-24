#!/usr/bin/env bash
# Checks each ghul-project.json as an editor uses it: that its sources compile with the libraries it names,
# and that every source file is in the sources of the nearest one above it. The builds take their sources
# from the same manifests, but only build some of them.
#
#   GHUL_COMPILER   the native compiler (default: the newest ghul-cli has installed)
#   JOBS            how many to check at once (default: 4)
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ./tools.sh

is_collection() { grep -q '"kind": "collection"' "$1/ghul-project.json"; }

check_project() {
    local folder="$1" options log file named
    options="$(mktemp)"

    if ! read_manifest "$folder"; then
        rm -f "$options"
        return 1
    fi

    (cd "$folder" && ghul project response-file --target native --output "$options" > /dev/null)
    log="$("$GHUL_COMPILER" "@$options" --type-check "${sources[@]}" 2>&1)" ||
        { echo "failed: $folder:"; grep error <<< "$log" || tail -5 <<< "$log"; rm -f "$options"; return 1; }
    rm -f "$options"

    named="$(printf '%s\n' "${sources[@]}")"
    while IFS= read -r file; do
        grep -qxF -- "$root/$file" <<< "$named" || { echo "failed: $folder/ghul-project.json doesn't name $file"; return 1; }
    done < <(owned_by "$folder")
}

# owned_by <folder>: the source files that have no manifest nearer than the folder's.
owned_by() {
    local file directory
    while IFS= read -r file; do
        directory="$(dirname "$file")"
        while [[ "$directory" != . && ! -e "$directory/ghul-project.json" ]]; do directory="$(dirname "$directory")"; done
        [[ "$directory" == "$1" ]] && echo "$file"
    done < <(find "$1" -name out -prune -o -name '*.ghul' -printf '%P\n' | sed "s|^|$1/|; s|^\./||")
    return 0
}

export -f check_project owned_by read_manifest

folders=()
while read -r manifest; do
    folder="$(dirname "${manifest#./}")"
    is_collection "$folder" || folders+=("$folder")
done < <(find . \( -name out -o -name '.?*' \) -prune -o -name ghul-project.json -print | sort)

if printf '%s\n' "${folders[@]}" | root="$root" xargs -P "${JOBS:-4}" -I{} bash -c 'check_project "$1"' _ {}; then
    echo "all ${#folders[@]} projects compile"
else
    exit 1
fi
