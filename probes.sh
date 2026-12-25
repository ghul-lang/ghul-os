#!/usr/bin/env bash
# Tries the programs in probes/, which use features that the kernel doesn't have yet. Prints what happened when each ran,
# or what is missing if it doesn't link. When a feature works, move its program to tests/works/.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export here

probe() {
    local name="$1" out="$here/out/probes/$1" missing
    mkdir -p "$out"

    if OUT="$out" PROGRAM="$here/probes/$name" "$here/build.sh" > "$out/build.log" 2>&1; then
        printf '%s: %s\n' "$name" "$(OUT="$out" "$here/run.sh" 2>&1 | tr -d '\r' | grep -E '^(probe|kernel stopped|run):' | tr '\n' ' ')"
    else
        missing="$(sed -n "s/.*undefined reference to \`\(.*\)'/\1/p" "$out/build.log" | sort -u | tr '\n' ' ')"
        printf '%s lacks: %s\n' "$name" "${missing:-$(grep -m1 error "$out/build.log")}"
    fi
}
export -f probe

names=("$@")
[[ ${#names[@]} == 0 ]] && mapfile -t names < <(cd "$here/probes" && ls -d */ | tr -d /)
printf '%s\n' "${names[@]}" | xargs -P "${JOBS:-4}" -I{} bash -c 'probe "$1"' _ {} | sort
