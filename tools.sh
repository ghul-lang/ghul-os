# Finds the tools, and has functions that build programs with them. Other scripts source this file.
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# The services in the kernel of each release. In QEMU, usb is for the tablet that start.sh gives the machine.
RELEASE_SERVICES="first display console disk files usb network mount recorder"

# has_services <kernel> <service>...: whether the kernel has all of those services. It names those that are missing.
has_services() {
    local kernel="$1" names service missing=0
    shift
    names="$(strings -n 3 "$kernel")"
    for service in "$@"; do
        grep -qx -e "$service" <<< "$names" || { echo "the kernel doesn't have the service $service" >&2; missing=1; }
    done
    return $missing
}

# newest <file>...: prints the file with the highest version, or nothing if there aren't any. The version is the
# directory in the path whose name has only numbers and dots.
newest() {
    local file
    for file in "$@"; do
        if [[ -e "$file" && "$file" =~ /v?([0-9]+(\.[0-9]+)+)/ ]]; then echo "${BASH_REMATCH[1]} $file"; fi
    done | sort -V | tail -1 | cut -d' ' -f2-
}

# is_at_least <file> <version>: whether the version in the file's path is that one or a later one.
is_at_least() {
    [[ "$1" =~ /v?([0-9]+(\.[0-9]+)+)/ && "$(printf '%s\n' "$2" "${BASH_REMATCH[1]}" | sort -V | head -1)" == "$2" ]]
}

# require <file> <version> <name> <variable>: stops the script if the version in the file's path is older than that one, or if
# there isn't a file.
require() {
    is_at_least "$1" "$2" && return
    echo "This needs $3 $2 or later, but the newest one here after \`ghul install\` is ${1:-none}. If $2 was released a short time ago, try again later, or set $4 to the path of that version." >&2
    exit 1
}

# fetched <repository> <version>: prints the directory in out/fetched that has that release. Downloads the release
# first if it isn't there. Several tests can call this at once, so it uses a lock.
fetched() {
    local directory="$root/out/fetched/$1-$2"
    mkdir -p "$root/out/fetched"
    (
        flock 9
        [[ -d "$directory" ]] && exit 0
        echo "fetching $1 $2" >&2
        rm -rf "$directory.part"
        git -c advice.detachedHead=false clone --quiet --depth 1 --branch "v$2" "https://github.com/ghul-lang/$1" "$directory.part" >&2 &&
            { [[ "$1" != ghul-link ]] || (cd "$directory.part/command" && ghul build --target native >&2); } &&
            mv "$directory.part" "$directory"
    ) 9> "$root/out/fetched/lock" || { echo "can't get $1 $2" >&2; return 1; }
    echo "$directory"
}

# is_release <directory> <version>: whether the directory is an unchanged checkout of that release. The version in the
# files isn't enough to tell, because the commits after a release have the same one.
is_release() {
    [[ -d "$1" ]] && git -C "$1" tag --points-at HEAD 2> /dev/null | grep -qxF "v$2" && [[ -z "$(git -C "$1" status --porcelain)" ]]
}

find_compiler() { newest "$HOME"/.cache/ghul-cli/compilers/llvm/*/ghul-compiler; }
find_llvm() { newest "$HOME"/.cache/{ghul-native-gate,ghul-cli/tools}/ghul-llvm/*/*/bin/ghul-llvm; }

# Choose each tool. If its variable is set, use that. Otherwise use what this computer has, if it is new enough, or
# else install it with `ghul` or download the release below.
LINK_VERSION=0.1.3

# The system's own version, which it shows when it starts. CI sets it to the version that it will release, with -beta.1 or
# similar at the end for a pull request. That part is left out, because the release has the same files.
SYSTEM_VERSION="${SYSTEM_VERSION:-$(cat "$(dirname "${BASH_SOURCE[0]}")/VERSION")}"
SYSTEM_VERSION="${SYSTEM_VERSION#v}"
export SYSTEM_VERSION="${SYSTEM_VERSION%%-*}"
# The oldest compiler that compiles the lines of a session, and the programs that `run` starts, correctly. With an older
# one, `run` can't start a program that has several files, some errors of the file service aren't returned, and an analyser
# runs out of memory or loses types after some edits. The editor also needs this version to indent new lines, and the shell
# needs it for the report about its libraries. An older one only warns if a program uses a library that its manifest doesn't
# list, and puts a program's own names in a namespace.
COMPILER_VERSION=99.0.0
# The oldest ghul-llvm that can build the runtime library's collector, and that has libghul-scan.a.
LLVM_VERSION=1.27.0
RUNTIME_VERSION=65.2.0

# The address where every program starts. It has to be the same as in src/processes.ghul.
PROGRAM_BASE=0x8000000000

if [[ -z "${GHUL_COMPILER:-}" ]]; then
    GHUL_COMPILER="$(find_compiler)"
    is_at_least "$GHUL_COMPILER" "$COMPILER_VERSION" || { ghul install compiler --compiler-host native >&2; GHUL_COMPILER="$(find_compiler)"; }
    require "$GHUL_COMPILER" "$COMPILER_VERSION" "the compiler" GHUL_COMPILER
fi

if [[ -z "${GHUL_LLVM:-}" ]]; then
    GHUL_LLVM="$(find_llvm)"
    is_at_least "$GHUL_LLVM" "$LLVM_VERSION" || { ghul install llvm >&2; GHUL_LLVM="$(find_llvm)"; }
    require "$GHUL_LLVM" "$LLVM_VERSION" ghul-llvm GHUL_LLVM
fi

if [[ -z "${GHUL_RUNTIME:-}" ]]; then
    GHUL_RUNTIME="$root/../ghul-runtime"
    is_release "$GHUL_RUNTIME" "$RUNTIME_VERSION" || GHUL_RUNTIME="$(fetched ghul-runtime "$RUNTIME_VERSION")"
fi

if [[ -z "${GHUL_LINK:-}" ]]; then
    GHUL_LINK="$root/../ghul-link/command/out/native/ghul-link"
    [[ -x "$GHUL_LINK" ]] || GHUL_LINK="$(fetched ghul-link "$LINK_VERSION")/command/out/native/ghul-link"
fi

export GHUL_COMPILER GHUL_LLVM GHUL_RUNTIME GHUL_LINK

# read_manifest <folder>: reads the ghul-project.json in the folder. Editors read the same files, so an editor shows
# errors for the same sources that this builds. It sets:
# - sources: the source files
# - fetched_libraries: the compiler's arguments for the names that the project defines, and for its libraries from
#   other repositories, but not for the runtime library. `ghul` downloads those libraries
read_manifest() {
    local folder options globs pattern file line
    folder="$(cd "$1" && pwd)"
    options="$(mktemp)"; globs="$(mktemp)"

    (cd "$folder" && ghul project response-file --target native --output "$options" --source-globs "$globs") >&2 ||
        { rm -f "$options" "$globs"; echo "can't read the manifest in $1" >&2; return 1; }

    sources=()
    while IFS= read -r pattern; do
        # $pattern isn't quoted, so that it matches files.
        for file in "$folder"/$pattern; do
            [[ -e "$file" ]] || { rm -f "$options" "$globs"; echo "$1/ghul-project.json: no file is named $pattern" >&2; return 1; }
            sources+=("$(realpath -s "$file")")
        done
    done < "$globs"

    mapfile -t fetched_libraries < <(sed -n 's/^--define //p' "$options" | sed 'i --define')
    while IFS= read -r line; do
        line="${line#--library-source }"
        [[ "$line" == @(ghul-runtime|ghul-os)@*=* || "$line" != *@*=/* ]] && continue
        mapfile -t -O "${#fetched_libraries[@]}" fetched_libraries < <(echo --library-source; echo "$line"; grep -F "${line#*=}/" "$options")
    done < <(grep '^--library-source ' "$options")

    rm -f "$options" "$globs"
}

# find_library: sets `library` to the compiler's arguments for the runtime library, and for the libraries that
# LIBRARIES names.
find_library() {
    local version runtime name
    runtime="$(cd "$GHUL_RUNTIME" && pwd)"
    version="$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$runtime/ghul-project.json" | head -1)"
    mapfile -t library < <(find "$runtime/ghul-core/src" "$runtime/ghul-runtime/src" -name '*.ghul' | sort)
    library+=(--library-source "ghul-runtime@${version:-63.0.0}=$runtime")

    for name in ${LIBRARIES:-}; do
        library+=(--library-source "${name//\//-}@0.0.0=$root/$name")
    done
}

# keep_built <file> <function> <argument>...: calls the function to make the file, with a path for the file and then the
# arguments. The function has to use only the arguments, `library` and the options that are named below.
#
# Most of the tests build the same kernels, services and tools. So this keeps each file in out/kept, and copies it from
# there if it is asked for the same again. The name there is a hash of everything that the file is made from, so a change to
# any of that makes a new one. If several tests ask for the same at once, one makes it and the others wait. The compiler's
# output stays beside the file, and so does program.ll.
#
# Bash doesn't stop at an error in the function, whatever the script's options are, because of how this calls it. So each
# command there that can fail has to return.
keep_built() {
    local file="$1" key kept item; shift

    # A response file names other files, and the key doesn't have what is in those.
    for item in "$@"; do
        [[ "$item" != @* ]] || { "$1" "$file" "${@:2}"; return; }
    done

    key="$(build_key "$@")" && [[ -n "$key" ]] || return 1
    kept="$root/out/kept/$key"
    mkdir -p "$kept" "$(dirname "$file")"
    touch "$kept"
    (
        flock 9
        # The file gets its name last, so if it is there, it is complete.
        [[ -e "$kept/built" ]] || { rm -f "$kept"/making* && "$1" "$kept/making" "${@:2}" && mv "$kept/making" "$kept/built"; }
    ) 9> "$kept/lock" || return 1
    cp --remove-destination "$kept/built" "$file"
}

# build_key <function> <argument>...: prints a hash of what the function would use: the tools, this file, the options, and
# the arguments. For a source, that is its name and contents, because a program can write the place that an exception came
# from. For an object file it is only the contents, because each test has its own copy.
build_key() {
    local item sources=() objects=()
    for item in "${library[@]}" "$@"; do
        [[ -f "$item" ]] || continue
        if [[ "$item" == *.o ]]; then objects+=("$item"); else sources+=("$item"); fi
    done
    (
        set -eo pipefail
        {
            stat -L -c '%n %s %Y' "$GHUL_COMPILER" "$GHUL_LLVM" "$GHUL_LINK"
            printf '%s\n' "${OPTIMISE:-}" "${NO_ALLOCATE:-}" "${NO_ALLOCATE_EXTERNS:-}" "$PROGRAM_BASE" "${library[@]}"
            for item in "$@"; do [[ "$item" == *.o ]] || printf '%s\n' "$item"; done
            sha256sum "$root/tools.sh" "${sources[@]}"
            for item in "${objects[@]}"; do sha256sum < "$item"; done
        } | sha256sum | cut -d' ' -f1
    )
}

# compile_object <directory> <source>...: compiles to program.o in the directory, with ghūl's own collector. The code is for
# any x86-64 processor, because the firmware doesn't turn AVX on.
#
# These variables are options:
# - NO_ALLOCATE: the names of functions that must not allocate or throw, or call anything that does. The build fails
#   if they do
# - NO_ALLOCATE_EXTERNS: the assembly functions that those functions can call
# - LIBRARIES: directories of the sources to compile as libraries. A type with a finalizer has to be in one. The
#   program's own global names can't be used in them
compile_object() {
    local directory="$1" library; shift
    find_library
    keep_built "$directory/program.o" make_object "$@"
}

# make_object <file> <source>...: does the work of compile_object. See keep_built.
make_object() {
    local file="$1" directory name; shift
    directory="$(dirname "$file")"
    "$GHUL_COMPILER" --target native --no-line-tables --llvm-no-link --llvm-collector ghul \
        --llvm-output "$directory/program.ll" -o "$directory/unused" "${library[@]}" "$@" > "$directory/compile.log" 2>&1 \
        || { cat "$directory/compile.log" >&2; return 1; }

    # LLVM lets a function use the 128 bytes below the stack pointer. Turn that off, because an interrupt overwrites
    # them.
    sed -i -E 's/^(define .*\))/\1 noredzone/' "$directory/program.ll"

    # Mark the functions that must not allocate, so that ghul-llvm checks them. The mark is meant for the collector's
    # own code. Without optimization, the code still has branches that can never run, so the check would fail, and it
    # is left out.
    [[ "${OPTIMISE:-2}" == 0 ]] && local NO_ALLOCATE=
    for name in ${NO_ALLOCATE:-}; do
        grep -q "^define .*@$name(" "$directory/program.ll" || { echo "there is no function $name to check" >&2; return 1; }
        sed -i -E "/^define .*@$name\(/s/ noredzone/ noredzone noinline \"ghul-no-allocate\"/" "$directory/program.ll"
    done
    for name in ${NO_ALLOCATE_EXTERNS:-}; do
        sed -i -E "/^declare .*@$name\(/s/\)([^)]*)$/)\1 \"ghul-no-allocate\"/" "$directory/program.ll"
    done

    # Run ghul-llvm twice. The first run optimizes the code, and adds the list of references that the collector reads.
    # The second run compiles the result with whole-obj, because only that makes code that works at any address.
    # whole-obj can't be used with --collector=ghul, so one run can't do both.
    #
    # whole-obj also links the C runtime. --keep keeps the object from before that, which is the one to use. The link
    # needs libghul-scan.a, which is otherwise only added with --collector=ghul.
    "$GHUL_LLVM" --emit=ll --collector=ghul --cpu=x86-64 "-O${OPTIMISE:-2}" -o "$directory/rooted.ll" "$directory/program.ll" || return 1
    "$GHUL_LLVM" --emit=whole-obj --keep --cpu=x86-64 "-O${OPTIMISE:-2}" --passes=verify -o "$directory/whole.o" "$directory/rooted.ll" \
        "$(dirname "$GHUL_LLVM")"/../lib/x86_64-unknown-linux-musl/libghul-scan.a || return 1
    rm -f "$directory/whole.o" "$directory/whole.o.bc" "$directory/rooted.ll"
    mv "$directory/whole.o.o" "$file"
}

# compile_without_llvm <directory> <object>... -- <source>...: compiles and links program.elf in the directory, with
# the compiler's own code generator and linker. This can't check which functions allocate.
#
# These variables are options:
# - CELL: the compiler's options for a base program or a module, which it builds as cells
# - FILE: a different name for program.elf
compile_without_llvm() {
    local directory="$1" library; shift
    find_library
    # The compiler writes files about a module beside it, and the next module needs them. So don't keep modules.
    if [[ -n "${CELL:-}" ]]; then
        make_without_llvm "$directory/${FILE:-program.elf}" "$@"
    else
        keep_built "$directory/${FILE:-program.elf}" make_without_llvm "$@"
    fi
}

# make_without_llvm <file> <object>... -- <source>...: does the work of compile_without_llvm. See keep_built.
make_without_llvm() {
    local file="$1" log inputs=(); shift
    log="$(dirname "$file")/compile.log"
    while [[ "$1" != -- ]]; do inputs+=(--native-input "$1"); shift; done
    shift

    "$GHUL_COMPILER" --target native --x86-no-llvm --x86-no-runtime --x86-base "$PROGRAM_BASE" --llvm-collector ghul \
        --no-line-tables --optimise "${OPTIMISE:-2}" \
        ${CELL:-} "${inputs[@]}" -o "$file" "${library[@]}" "$@" > "$log" 2>&1 \
        || { cat "$log" >&2; return 1; }
}

# build_program <directory> <folder, source or assembly>...: builds program.elf in the directory, for the system to
# run. A folder stands for the sources that its manifest names, and the assembly files beside them.
#
# These variables are options:
# - RTTI=1: add the sources in format/ and connection/
# - WITHOUT_LLVM=1: build without LLVM
# - HEAP_PERCENT: how much of the program's memory its heap can use before the collector runs. Don't set it for a
#   program that starts others, because their memory comes out of its own
build_program() {
    mkdir -p "$1"
    # Two tests can build the same program in the same directory at once. The second one waits, and then builds it from
    # what the first one kept.
    (
        flock 9
        build_program_here "$@"
    ) 9> "$1/lock"
}

# build_program_here <directory> <folder, source or assembly>...: does the work of build_program.
build_program_here() {
    local directory="$1" file object given=() all=() assembly=() objects=() sources fetched_libraries libraries_given=(); shift
    local machine="$root/machine/x86-64"

    for file in "$@"; do
        if [[ -d "$file" ]]; then
            read_manifest "$file" || return 1
            given+=("${sources[@]}")
            libraries_given+=("${fetched_libraries[@]}")
            mapfile -t -O "${#assembly[@]}" assembly < <(find $(dirname "${sources[@]}" | sort -u) -maxdepth 1 -name '*.s')
        elif [[ "$file" == *.s ]]; then
            assembly+=("$file")
        else
            given+=("$file")
        fi
    done

    # The manifest always has format/ and connection/, but leave them out if the program doesn't use them.
    read_manifest "$root" || return 1
    for file in "${sources[@]}"; do
        [[ -z "${RTTI:-}" && "$file" == "$root"/@(format|connection)/* ]] || all+=("$file")
    done

    # format/ uses reflection on the types that are marked @reflected(), and on the types that those use.
    local libraries="common program bigint machine/x86-64/common" flags=()
    if [[ -n "${RTTI:-}" ]]; then
        libraries="$libraries format connection"
        flags=(--rtti-roots)
    fi

    for file in "$machine"/{common,program}/*.s "${assembly[@]}"; do
        object="$directory/$(basename "$file" .s).o"
        as -I "$root" --defsym PROGRAM=1 --defsym COLLECT_EVERY="${COLLECT_EVERY:-0}" --defsym HEAP_PERCENT="${HEAP_PERCENT:-0}" --defsym MAX_HEAP_MB="${MAX_HEAP_MB:-0}" "$file" -o "$object"
        objects+=("$object")
    done

    if [[ -n "${WITHOUT_LLVM:-}" ]]; then
        LIBRARIES="$libraries" compile_without_llvm "$directory" "${objects[@]}" -- "${libraries_given[@]}" "${all[@]}" "${given[@]}" "${flags[@]}"
        return
    fi

    NO_ALLOCATE="Memory.allocate Memory.map Memory.free Memory.allowed Console.write_text Events._milliseconds Events._date" \
    NO_ALLOCATE_EXTERNS="system_call" LIBRARIES="$libraries" \
        compile_object "$directory" "${libraries_given[@]}" "${all[@]}" "${given[@]}" "${flags[@]}"

    # Something else can be copying the program from before, so replace it only when the new one is complete.
    "$GHUL_LINK" --base "$PROGRAM_BASE" -o "$directory/linking.elf" "${objects[@]}" "$directory/program.o" &&
        mv "$directory/linking.elf" "$directory/program.elf"
}

# build_modules <directory> <program> <module>...: builds a base program, and each source after it as a
# module that the program can load while it runs. The base program is program.elf, and each module's file has the name of its
# source. Each module can use the base program and the modules before it. The 256 MB from PROGRAM_BASE are for the base program
# itself, and the modules come after that.
build_modules() {
    local directory="$1" modules=("$2") system=() sources file module count=0; shift 2
    CELL="--cell-link 0" WITHOUT_LLVM=1 build_program "$directory" "${modules[@]}" "$root/machine/x86-64/session/session.s" || return 1

    read_manifest "$root" || return 1
    for file in "${sources[@]}"; do
        [[ "$file" == "$root"/@(format|connection)/* ]] || system+=("$file")
    done

    for module in "$@"; do
        modules+=("$module")
        count=$((count + 1))
        LIBRARIES="common program bigint machine/x86-64/common" CELL="--cell-link $count" FILE="$(basename "$module" .ghul).elf" \
            PROGRAM_BASE="$(printf '0x%x' $((PROGRAM_BASE + 0x10000000 + count * 0x1000000)))" \
            compile_without_llvm "$directory" -- "${system[@]}" "${modules[@]}" || return 1
    done
}

# build_linux <file> <folder or source>...: builds a program for this computer. A folder stands for the sources that
# its manifest names.
build_linux() {
    local file="$1" runtime library all=() sources fetched_libraries item; shift
    for item in "$@"; do
        if [[ -d "$item" ]]; then
            read_manifest "$item" || return 1
            all+=("${fetched_libraries[@]}" "${sources[@]}")
        else
            all+=("$item")
        fi
    done
    runtime="$(cd "$GHUL_RUNTIME" && pwd)"
    mapfile -t library < <(find "$runtime/ghul-core/src" "$runtime/ghul-runtime/src" -name '*.ghul' | sort)
    keep_built "$file" make_linux --library-source "ghul-runtime@0.0.0=$runtime" "${all[@]}"
}

# make_linux <file> <argument>...: does the work of build_linux. See keep_built.
make_linux() {
    local file="$1"; shift
    PATH="$(dirname "$GHUL_LLVM"):$PATH" "$GHUL_COMPILER" --target native --optimise "${OPTIMISE:-1}" \
        "${library[@]}" "$@" -o "$file" > "$file.log" 2>&1 \
        || { cat "$file.log" >&2; return 1; }
}
