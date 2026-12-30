#!/usr/bin/env bash
# Checks each ghul-project.json in the way that an editor uses it. Its sources have to compile with the libraries that it
# names, and it has to name every source file that doesn't have a nearer manifest. The builds use the same manifests, but
# don't build all of them.
#
#   GHUL_COMPILER   the native compiler (default: the newest that ghul-cli has installed)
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

    # These two don't name a file on purpose, to test which files the shell compiles.
    [[ "$folder" != tests/shell/programs/adds && "$folder" != tests/shell/programs/several ]] || return 0

    named="$(printf '%s\n' "${sources[@]}")"
    while IFS= read -r file; do
        grep -qxF -- "$root/$file" <<< "$named" || { echo "failed: $folder/ghul-project.json doesn't name $file"; return 1; }
    done < <(owned_by "$folder")
}

# owned_by <folder>: lists the source files that belong to the manifest in the folder, which are those without a
# nearer one.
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
    # The first three are wrong on purpose, to test what the shell shows for one, to test the warning about a library that isn't listed,
    # and to give the agent something to correct. The agent finds the others in one directory, and their manifests don't name the
    # runtime library.
    [[ "$folder" != tests/shell/programs/unclear && "$folder" != tests/shell/programs/adds/unlisted && "$folder" != tests/shell/agent/counts && "$folder" != tests/shell/agent/several/* ]] || continue
    is_collection "$folder" || folders+=("$folder")
done < <(find . \( -name out -o -name '.?*' \) -prune -o -name ghul-project.json -print | sort)

if printf '%s\n' "${folders[@]}" | root="$root" xargs -P "${JOBS:-4}" -I{} bash -c 'check_project "$1"' _ {}; then
    echo "all ${#folders[@]} projects compile"
else
    exit 1
fi
