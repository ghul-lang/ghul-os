#!/usr/bin/env bash
# Copies its input to its output. If a line has a place in the kernel, such as `image+0x1234`, or in the program that it
# runs, such as `program+0x1234`, this adds the name of the function there to the line.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="${OUT:-$here/out}"
names=()
program_names=()
PROGRAMS_START=0x8000000000

while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ (image|program)\+(0x[0-9a-f]+) ]]; then
        place=$((BASH_REMATCH[2])); name=

        # List the functions in order of address, the first time that they are needed.
        if [[ "${BASH_REMATCH[1]}" == image ]]; then
            [[ ${#names[@]} != 0 ]] || mapfile -t names < <(nm -n --defined-only "$out/kernel.elf" | grep -i ' t ')
            entries=("${names[@]}")
        else
            [[ ${#program_names[@]} != 0 ]] || mapfile -t program_names < <(nm -n --defined-only "$out/program/program.elf" 2>/dev/null | grep -i ' t ')
            entries=("${program_names[@]}")
            place=$((place + PROGRAMS_START))
        fi

        for entry in "${entries[@]}"; do
            (( 16#${entry%% *} <= place )) || break
            name="${entry#* ? }"
        done
        end=; [[ "$line" == *$'\r' ]] && end=$'\r'
        line="${line%$'\r'}  $name$end"
    fi
    printf '%s\n' "$line"
done
