#!/usr/bin/env bash
# Copies its input, adding to each place in the kernel's image, `image+0x1234`, the
# name of the function there, from the symbols in the kernel that was built.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
kernel="${OUT:-$here/out}/kernel.elf"
names=()

while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ image\+(0x[0-9a-f]+) ]]; then
        # Sorted by address, on the first place only.
        [[ ${#names[@]} != 0 ]] || mapfile -t names < <(nm -n --defined-only "$kernel" | grep -i ' t ')
        place=$((BASH_REMATCH[1])); name=
        for entry in "${names[@]}"; do
            (( 16#${entry%% *} <= place )) || break
            name="${entry#* ? }"
        done
        end=; [[ "$line" == *$'\r' ]] && end=$'\r'
        line="${line%$'\r'}  $name$end"
    fi
    printf '%s\n' "$line"
done
