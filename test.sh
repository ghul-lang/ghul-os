#!/usr/bin/env bash
# Builds and boots the kernel once for each test, four at a time (JOBS), and checks
# what it writes to the serial port. With names, runs only those tests.
#
# - hello: the kernel itself writes its line and stops normally
# - tests/works/: a feature of ghūl gives the right answer in the kernel
# - tests/stops/: a fault stops the kernel, and the report has each `// expect:` line,
#   where * is anything
# - tests/programs/: a program, with any assembly beside it, does what each `// expect:`
#   line says when the kernel runs it, and the kernel carries on
# - program-: a feature of ghūl from tests/works/ works in a program
# - several: programs that run at once, each with registers and memory of its own
# - messages: programs that call each other, and some that do it wrongly
# - console: the console service, programs that write and read through it, and one built with
#   other versions of its types
# - damaged: the kernel refuses executables with damaged headers, or loads them
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export here

check() {
    local name="$1" out="$here/out/tests/$1" file expected=() serial status want=0 line run= rtti= services= type=

    # The one kind that runs on Linux.
    if [[ "$name" == format ]]; then
        mkdir -p "$out"
        if ! OUT="$out" "$here/format/test.sh" > "$out/log" 2>&1; then
            echo "failed: format:"; tail -20 "$out/log"
            return 1
        fi
        echo "passed: format"
        return
    fi

    case "$name" in
        hello)   file="$here/src/hello.ghul"; expected=('hello from ghūl') ;;
        works/*) file="$here/tests/probe.ghul $here/tests/$name.ghul"; expected=('probe: works') ;;
        programs/*) file="$here/tests/run-program.ghul"; run="$here/tests/$name.ghul"
                 [[ -e "$here/tests/$name.s" ]] && run="$run $here/tests/$name.s"
                 mapfile -t expected < <(sed -n 's|^// expect: ||p' "$here/tests/$name.ghul")
                 [[ ${#expected[@]} != 0 ]] && expected+=('kernel: has all its memory' 'kernel: works') ;;
        damaged) file="$here/tests/run-damaged.ghul"; run="$here/tests/programs/hello.ghul"
                 expected=('loaded *' 'kernel: has all its memory' 'kernel: works') ;;
        several) file="$here/tests/run-several.ghul"; run="$here/tests/several/program.ghul $here/tests/several/registers.s"
                 expected=('1: 0 registers changed' '2: 0 registers changed' '3: 0 registers changed'
                     '1: kept 399800' '2: kept 399800' '1: had 1? MB' '1: slept 4' '  writing 0x100000'
                     'program stopped: it ran for longer than it is allowed to'
                     "ended: 1, 2, 3, 1, 2, stopped, 1, stopped, 1, refused: there isn't enough memory"
                     'took turns: true' 'stopped in time: true' 'ran for a while'
                     'kernel: has all its memory' 'kernel: works') ;;
        messages) file="$here/tests/run-messages.ghul"; run="$here/tests/messages/program.ghul"
                 mapfile -t expected < "$here/tests/messages/expected" ;;
        console) file="$here/tests/run-console.ghul"; rtti=1; services=console; type="$here/tests/console/typed"
                 run="$here/services/console/terminal.ghul $(echo "$here"/tests/console/*.ghul)"
                 mapfile -t expected < "$here/tests/console/expected"
                 # Every line of both programs, whole.
                 for ((i = 0; i < 200; i++)); do
                     expected+=("a$i aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa." "b$i bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.")
                 done ;;
        program-*) file="$here/tests/run-program.ghul"
                 run="$here/tests/run-probe.ghul $here/tests/works/${name#program-}.ghul"
                 expected=('probe: works' 'the program ended with 0' 'kernel: has all its memory' 'kernel: works') ;;
        stops/*) file="$here/tests/$name.ghul"; want=1
                 mapfile -t expected < <(sed -n 's|^// expect: ||p' "$file") ;;
    esac

    mkdir -p "$out"
    if ! OUT="$out" PROGRAM="$file" RUN="$run" RTTI="$rtti" SERVICES="$services" "$here/build.sh" > "$out/build.log" 2>&1; then
        echo "failed: $name doesn't build:"; grep -E 'error|undefined' "$out/build.log" | sort -u | head -5
        return 1
    fi

    # The firmware writes to the same port first.
    serial="$(OUT="$out" TYPE="$type" TIMEOUT="${TIMEOUT:-180}" "$here/run.sh" 2>&1)"; status=$?
    serial="$(tr -d '\r' <<< "$serial" | sed '1,/^BdsDxe: starting/d')"

    for line in "${expected[@]}"; do
        found=
        while IFS= read -r had; do
            # Unquoted, so that * matches anything.
            [[ "$had" == $line ]] && found=1
        done <<< "$serial"

        if [[ -z "$found" || $status != "$want" ]]; then
            echo "failed: $name (status $status, wanted $want): no line '$line' in:"
            sed 's/^/    /' <<< "$serial"
            return 1
        fi
    done

    [[ ${#expected[@]} != 0 ]] || { echo "failed: $name expects nothing"; return 1; }
    echo "passed: $name"
}
export -f check

names=("$@")
if [[ ${#names[@]} == 0 ]]; then
    names=(format hello damaged several messages console)
    for file in "$here"/tests/{works,stops,programs}/*.ghul; do
        file="${file#"$here/tests/"}"
        names+=("${file%.ghul}")
    done

    # Those that don't use the kernel itself.
    for file in $(grep -LE 'Clock|Memory|Machine' "$here"/tests/works/*.ghul); do
        names+=("program-$(basename "$file" .ghul)")
    done
fi

if printf '%s\n' "${names[@]}" | xargs -P "${JOBS:-4}" -I{} bash -c 'check "$1"' _ {}; then
    echo "all ${#names[@]} tests passed"
else
    echo "some tests failed" >&2
    exit 1
fi
