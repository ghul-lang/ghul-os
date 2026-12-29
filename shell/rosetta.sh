#!/usr/bin/env bash
# Collects the solutions of https://github.com/ghul-lang/ghul-rosetta-code that work on the system, for the shell's disk.
#
#   shell/rosetta.sh <directory>      which it makes. Then: shell/system.sh <image> <directory>
#
# Each task has a directory with its source, the files it reads and what it writes (`run.expected`). Some also have `run.in`,
# which is typed input, `run.session`, which is input to type yourself, or `run.args`, with an argument in each line.
#
#   INTEREST   only collect the tasks that ghul-rosetta-code rates at this or higher, from 1 to 5 (default: 1, for all)
#
# rosetta-without lists the tasks that are left out. Those are all that failed when every task was run on the system, at $COMMIT.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"

COMMIT=826b7e66ad77c2fa91dbb70af7ebd40d3aea30bc

[[ $# == 1 && ! -e "$1" ]] || { echo "name a directory that isn't there yet" >&2; exit 2; }
to="$1"
from="$root/out/fetched/ghul-rosetta-code-$COMMIT"

if [[ ! -d "$from" ]]; then
    echo "fetching ghul-rosetta-code" >&2
    # Something else can be fetching the same commit, so each has a temporary directory of its own. The first one that is
    # complete is kept.
    mkdir -p "$root/out/fetched"
    part="$(mktemp -d "$from.XXXXXX")"
    trap 'rm -rf "${part:?}"' EXIT
    git init --quiet "$part"
    git -C "$part" fetch --quiet --depth 1 https://github.com/ghul-lang/ghul-rosetta-code "$COMMIT"
    git -C "$part" -c advice.detachedHead=false checkout --quiet FETCH_HEAD
    mv --no-target-directory "$part" "$from" 2> /dev/null || [[ -d "$from" ]]
fi

declare -A without
while read -r name _; do
    [[ -z "$name" || "$name" == "#"* ]] || without["$name"]=1
done < "$here/rosetta-without"

# A task with several solutions has a directory for each, and each of them is a task here.
mapfile -t tasks < <(cd "$from/tasks" && find . -name run.expected -printf '%h\n' | sed 's#^\./##' | sort)
declare -A is_task
for task in "${tasks[@]}"; do is_task["$task"]=1; done

count=0
for task in "${tasks[@]}"; do
    [[ -z "${without[$task]:-}" ]] || continue
    if [[ "${INTEREST:-1}" -gt 1 ]]; then
        # The rating of a task with several solutions is in the directory above them.
        about="$from/tasks/$task/task.json"
        [[ -e "$about" ]] || about="$from/tasks/${task%%/*}/task.json"
        rating="$(sed -n 's/^ *"interest": *\([0-9]*\).*/\1/p' "$about")"
        [[ "${rating:-0}" -ge "$INTEREST" ]] || continue
    fi
    mkdir -p "$to/$task"
    count=$((count + 1))

    while IFS= read -r file; do
        inside="$file"
        while [[ "$inside" == */* ]]; do
            inside="${inside%/*}"
            [[ -z "${is_task[$task/$inside]:-}" ]] || continue 2
        done

        case "$file" in
            run.expected|run.in|run.session|run.args) ;;
            *.expected*|*.ghulproj|*.grep|test.json|task.json|run.*|ghul-project.json|tags|notes.md|wiki-output.txt|playground-*|*-exempt|*-capture) continue ;;
            *.keep|*.gitkeep) mkdir -p "$to/$task/$(dirname "${file#fixture/}")"; continue ;;
        esac

        # The files that a task starts with are beside its source when it runs.
        mkdir -p "$to/$task/$(dirname "${file#fixture/}")"
        cp "$from/tasks/$task/$file" "$to/$task/${file#fixture/}"
    done < <(cd "$from/tasks/$task" && find . -type f -o -type l | sed 's#^\./##')
done

cp "$from/LICENSE" "$to/LICENSE"
echo "$count tasks in $to"
