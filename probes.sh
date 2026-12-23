#!/usr/bin/env bash
# Tries one language feature at a time with nothing under it. For each file in probes/,
# builds a kernel that uses the feature. Prints what happened when it ran, or what is
# missing if it doesn't link. OPTIMISE=0 shows which features only work because the
# optimizer removes an allocation.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export here

probe() {
    local name="$1" out="$here/out/probes/$1" missing serial
    mkdir -p "$out"

    if NO_HEAP=stop OUT="$out" SOURCES="$here/src/machine.ghul $here/src/console.ghul $here/src/firmware.ghul $here/probes/main.ghul $here/probes/$name.ghul" \
        "$here/build.sh" > "$out/build.log" 2>&1; then
        serial="$(OUT="$out" "$here/run.sh" 2>&1 | tr -d '\r' | grep -E '^(probe|kernel stopped|run):' | tr '\n' ' ')"
        printf '%-18s runs     %s\n' "$name" "$serial"
    else
        missing="$(sed -n "s/.*undefined reference to \`\(.*\)'/\1/p" "$out/build.log" | sort -u | tr '\n' ' ')"
        printf '%-18s lacks    %s\n' "$name" "${missing:-$(grep -m1 error "$out/build.log")}"
    fi
}
export -f probe

names=("$@")
[[ ${#names[@]} == 0 ]] && mapfile -t names < <(cd "$here/probes" && ls *.ghul | grep -v '^main' | sed 's/\.ghul$//')
printf '%s\n' "${names[@]}" | xargs -P "${JOBS:-4}" -I{} bash -c 'probe "$1"' _ {} | sort
