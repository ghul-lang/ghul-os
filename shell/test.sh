#!/usr/bin/env bash
# Starts the shell on the system, types lines of ghūl, and checks what it shows.
#
# ../test.sh doesn't run this test, because it needs the compiler as a program for the system, and building that takes
# minutes and 5 GB of memory. If the compiler is already in $BUILT (default: ../out/compiler), it isn't built again.
# The rest takes about 3 minutes with KVM=1, and much longer without.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../tools.sh"
out="${OUT:-$root/out/shell}"
mkdir -p "$out"

# Start the proxy on this computer. The disk has a file that says where it is.
# A program that simulates a model is a service of this proxy.
(cd "$root/tests/shell/agent/model" && ghul build --target native) > "$out/model.log" 2>&1 || { tail -5 "$out/model.log"; exit 1; }
rm -f "$out/model-port"
"$root/tests/shell/agent/model/out/native/ghul-os-simulated-model" "$out" "$root/tests/shell/agent/replies" > "$out/model-port" 2>> "$out/model.log" &
model=$!
trap 'kill "$model" 2> /dev/null' EXIT
until [[ -s "$out/model-port" ]]; do
    kill -0 "$model" 2> /dev/null || { tail -5 "$out/model.log"; exit 1; }
    sleep 0.1
done
proxy="$("$root/proxy/start.sh" "$out" "agent model" "service model http://127.0.0.1:$(head -1 "$out/model-port")/v1/messages" \
    "model a-model" "thinking adaptive" "effort medium" "max-output 32000" "cache-prompt yes" "accepts-images yes" \
    "service text http://127.0.0.1:$(head -1 "$out/model-port")/v1/messages" "model b-model" "thinking adaptive")" || { tail -5 "$out/proxy.log"; exit 1; }
trap 'kill "$model" "$proxy" 2> /dev/null' EXIT
mkdir -p "$out/for-disk" "$out/empty"
cp "$out/network.txt" "$out/for-disk/network"

"$here/system.sh" "$out/disk.img" "$out/for-disk/network" "$root/tests/shell/notes.txt" "$root/tests/shell/programs" "$root/tests/shell/agent/"{counts,several} "$root/tests/shell/edit/notes" "$out/empty" > "$out/system.log" 2>&1 || { tail -5 "$out/system.log"; exit 1; }

# The release for QEMU has this kernel, which can use several processors. PROCESSORS sets how many the machine has.
SMP="${SMP:-all}" OUT="$out" PROGRAM="$root/src" RTTI=1 SERVICES="$RELEASE_SERVICES" \
    "$root/build.sh" > "$out/build.log" 2>&1 || { tail -5 "$out/build.log"; exit 1; }

# run.sh writes the whole output to `serial`. Compare only the lines that are left on the terminal, not each step of
# the typing.
OUT="$out" DISK="$out/disk.img" MEMORY=3072 NETWORK=user TYPE="$root/tests/shell/lines-typed" TIMEOUT="${TIMEOUT:-900}" "$root/run.sh" > "$out/log" 2>&1 || true

tr -d '\r' < "$out/log" | grep -xF "starting: ghūl OS $SYSTEM_VERSION" > /dev/null || { echo "failed: shell/test.sh: the kernel didn't show its version"; exit 1; }

# A line in the last shell's window sends a request.
grep -x '.* echo: 13 bytes' "$out/port" > /dev/null || { echo "failed: shell/test.sh: the shell in a window can't use the proxy"; exit 1; }

# list_processes: replaces what is different each time in the lines of `processes()`. It sorts the processes by name, leaves out those that aren't always
# there, and replaces the times, and the sizes and the number of processors in the totals.
list_processes() {
    awk '
        / (service|program) +[0-9.]+% / {
            name = $2 " " $3
            if (name ~ /^(first|display|disk|files) service$/ || name ~ /^(shell|session|session-manager) program$/) seen[name] = 1
            listing = 1
            next
        }
        listing && /^$/ {
            count = split("disk service,display service,files service,first service,session program,session-manager program,shell program", names, ",")
            for (i = 1; i <= count; i++) if (names[i] in seen) print "N " names[i]
            split("", seen); listing = 0
        }
        /^     (kernel|shared|free|total) .* MB/ { sub(/ .*[0-9.]+ MB/, "     " $1 " #"); gsub(/  +[0-9]+ processors?/, " 1 processor") }
        { print }'
}

# check_lines <log> <expected>: compares the lines that are left on the terminal. It leaves out the reports of compilers
# that ran out of memory because of other programs, and what the shell says before it compiles again, because there can
# be one or two of them each time. A line that uses all the memory either gets none for its heap, which ends it with
# status 3, or gets no page to copy one to that it changes, which rolls it back. That also depends on the other
# programs, so both are the same here. The end of the address where a stack is full depends on how the compiler was
# built.
check_lines() {
    LC_ALL=C awk -f "$here/shown.awk" "$1" | sed -e '1,/^BdsDxe: starting/d' -e '/ program+0x/d' -e '/^starting: /d' -e '/^compiling again, /d' |
        list_processes |
        sed -z -e "s/\n\?\n\(process terminated: out of memory\n  [0-9]* bytes were asked for, and there isn't that much left\)\nthe line exited with status 3, and/\n\1\nthe line went wrong: there isn't enough memory to keep what it changes, and/g" \
            -e "s/\n\?\nprocess terminated: out of memory\n  [0-9]* bytes were asked for, and there isn't that much left//g" \
            -e "s/\n\?\nprocess rolled back: there isn't enough memory to keep what it changes\n  writing 0x[0-9a-f]*//g" \
            -e 's/\(the stack is full\n  writing 0x[0-9a-f]*\)[0-9a-f]\{3\}\n/\1###\n/g' > "$1.shown"
    diff <(sed "s/VERSION$/$SYSTEM_VERSION/" "$root/tests/shell/$2") "$1.shown" || { echo "failed: shell/test.sh: $2"; exit 1; }
}

check_lines "$out/log" lines-expected
(cd "$out" && sha256sum --check --quiet "$root/tests/shell/lines-pictures") || {
    echo "failed: shell/test.sh: a screenshot has changed. Look at those in $out, and if they are right, put their sums in tests/shell/lines-pictures"
    exit 1
}
"$root/files/image.sh" "$out/disk.img" check

# The coding agent, with the simulated model. `results` has what each tool returned to the model.
# The settings have a server for remote programs, so that the session manager has the handles that the agent's programs must not get.
{ cat "$out/network.txt"; printf 'remote-server 10.0.2.2:9\nremote-server-key %064d\n' 0; } > "$out/network-with-remote.txt"
"$root/files/image.sh" "$out/disk.img" put network "$out/network-with-remote.txt"
OUT="$out" DISK="$out/disk.img" MEMORY=3072 NETWORK=user TYPE="$root/tests/shell/agent/typed" TIMEOUT="${TIMEOUT:-900}" "$root/run.sh" > "$out/log-agent" 2>&1 || true
check_lines "$out/log-agent" agent/expected
diff "$root/tests/shell/agent/results" "$out/results" || { echo "failed: shell/test.sh: what the agent's tools returned"; exit 1; }
"$root/files/image.sh" "$out/disk.img" put network "$out/network.txt"
"$root/files/image.sh" "$out/disk.img" check

# Without a screen, a program that runs beside the shell writes above the line that is being typed.
OUT="$out" DISK="$out/disk.img" MEMORY=3072 NO_SCREEN=1 NETWORK=user TYPE="$root/tests/shell/lines-typed-without-screen" TIMEOUT="${TIMEOUT:-900}" "$root/run.sh" > "$out/log-without-screen" 2>&1 || true
check_lines "$out/log-without-screen" lines-expected-without-screen
# Nothing else runs when it compiles the first program, so there has to be enough memory.
LC_ALL=C awk -f "$here/shown.awk" "$out/log-without-screen" | sed '/^types: 2/q' | grep '^compiling again' && { echo "failed: shell/test.sh: the build server couldn't compile a program with many types of list"; exit 1; }
"$root/files/image.sh" "$out/disk.img" check

# The editor, in the shell's own console and then in windows.
OUT="$out" DISK="$out/disk.img" MEMORY=3072 NO_SCREEN=1 TYPE="$root/tests/shell/edit/typed" TIMEOUT="${TIMEOUT:-300}" "$root/run.sh" > "$out/log-edit" 2>&1 || true
check_lines "$out/log-edit" edit/expected
"$root/files/image.sh" "$out/disk.img" get notes/a.txt "$out/saved"
diff "$root/tests/shell/edit/saved" "$out/saved" || { echo "failed: shell/test.sh: the file isn't what the editor should have saved"; exit 1; }
OUT="$out" DISK="$out/disk.img" MEMORY=3072 TYPE="$root/tests/shell/edit/windows-typed" TIMEOUT="${TIMEOUT:-300}" "$root/run.sh" > "$out/log-windows" 2>&1 || true
check_lines "$out/log-windows" edit/windows-expected
(cd "$out" && sha256sum --check --quiet "$root/tests/shell/edit/windows-pictures") || { echo "failed: shell/test.sh: a screenshot of the editor's windows has changed"; exit 1; }
"$root/files/image.sh" "$out/disk.img" check

# Compile, run and edit a program that is on this computer, using the file server.
rm -rf "$out/served"
mkdir -p "$out/served/greets"
# The editor has to use the directory `greets`, and not the collection.
printf '{ "kind": "collection" }\n' > "$out/served/ghul-project.json"
printf 'use IO.Std.write_line\n\nwrite_line("hello from Linux")\n' > "$out/served/greets/greets.ghul"
files="$("$root/file-server/start.sh" "$out")" || { tail -5 "$out/file-server.log"; exit 1; }
trap 'kill "$proxy" "$files"' EXIT
"$root/files/image.sh" "$out/disk.img" put network "$out/network.txt"
# After the editor saves the file for the first time, this changes it too, so the editor's next save has to be refused.
{
    until grep -q "from ghul-os" "$out/served/greets/greets.ghul"; do sleep 0.1; done
    echo 'write_line("and again from Linux")' >> "$out/served/greets/greets.ghul"
} &
change=$!
trap 'kill "$proxy" "$files" "$change" 2> /dev/null' EXIT
OUT="$out" DISK="$out/disk.img" MEMORY=3072 NO_SCREEN=1 NETWORK=user TYPE="$root/tests/shell/dev-box-typed" TIMEOUT="${TIMEOUT:-300}" "$root/run.sh" > "$out/log-dev-box" 2>&1 || true
check_lines "$out/log-dev-box" dev-box-expected
diff "$root/tests/shell/dev-box-saved" "$out/served/greets/greets.ghul" || { echo "failed: shell/test.sh: the editor didn't save the file on this computer"; exit 1; }
"$root/files/image.sh" "$out/disk.img" check

# Record the screen, and save it on this computer. The settings do not have a server for remote programs, so that call is refused.
OUT="$out" "$root/screen-stream/receiver/build.sh" > "$out/receiver.log" 2>&1 || { tail -5 "$out/receiver.log"; exit 1; }
rm -f "$out/receiver-port"
"$out/ghul-os-screen-receiver" receive 127.0.0.1:0 "$out/recording" > "$out/receiver-port" 2>> "$out/receiver.log" &
receiver=$!
trap 'kill "$proxy" "$files" "$change" "$receiver" 2> /dev/null' EXIT
until [[ -s "$out/receiver-port" ]]; do
    kill -0 "$receiver" 2> /dev/null || { tail -5 "$out/receiver.log"; exit 1; }
    sleep 0.1
done
sed 's/^port /screen-receiver 10.0.2.2:/' "$out/receiver-port" >> "$out/network.txt"
"$root/files/image.sh" "$out/disk.img" put network "$out/network.txt"
OUT="$out" DISK="$out/disk.img" MEMORY=3072 NETWORK=user TYPE="$root/tests/shell/recording/typed" TIMEOUT="${TIMEOUT:-300}" "$root/run.sh" > "$out/log-recording" 2>&1 || true
LC_ALL=C awk -f "$here/shown.awk" "$out/log-recording" | sed -e '1,/^BdsDxe: starting/d' -e '/^starting: /d' -e '/^recorded /s/[0-9][0-9]*/#/g' > "$out/log-recording.shown"
diff "$root/tests/shell/recording/expected" "$out/log-recording.shown" || { echo "failed: shell/test.sh: recording the screen"; exit 1; }
"$out/ghul-os-screen-receiver" about "$out/recording" > "$out/recording-about"
grep -q '^[1-9][0-9]* frames, 0 missing, 0 not complete' "$out/recording-about" || { echo "failed: shell/test.sh: $(cat "$out/recording-about")"; exit 1; }
echo "passed: shell/test.sh"
