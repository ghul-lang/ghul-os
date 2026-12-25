# Finds the tools, and compiles ghūl to an object without the C runtime. Sourced.
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# newest <file>...: the one with the highest version, which is the directory name in its path
# that is numbers and dots. Nothing if there isn't one.
newest() {
    local file
    for file in "$@"; do
        if [[ -e "$file" && "$file" =~ /v?([0-9]+(\.[0-9]+)+)/ ]]; then echo "${BASH_REMATCH[1]} $file"; fi
    done | sort -V | tail -1 | cut -d' ' -f2-
}

# is_at_least <file> <version>: whether the version in the path is that or a later one.
is_at_least() {
    [[ "$1" =~ /v?([0-9]+(\.[0-9]+)+)/ && "$(printf '%s\n' "$2" "${BASH_REMATCH[1]}" | sort -V | head -1)" == "$2" ]]
}

# fetched <repository> <version>: the directory of that release, in out/fetched, and fetches it
# first if it isn't there. Tests build at once, so only one of them fetches.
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

# is_release <directory> <version>: whether it has that release checked out, without changes. The version that its files have
# doesn't tell, because later commits keep it.
is_release() {
    [[ -d "$1" ]] && git -C "$1" tag --points-at HEAD 2> /dev/null | grep -qxF "v$2" && [[ -z "$(git -C "$1" status --porcelain)" ]]
}

find_compiler() { newest "$HOME"/.cache/ghul-cli/compilers/llvm/*/ghul-compiler; }
find_llvm() { newest "$HOME"/.cache/{ghul-native-gate,ghul-cli/tools}/ghul-llvm/*/*/bin/ghul-llvm; }

# What each variable names, or else what this machine has, or else what `ghul` installs and
# the releases below.
LINK_VERSION=0.1.3
# The oldest that can link the lines of a session without LLVM.
COMPILER_VERSION=97.21.0
# The oldest that can build the runtime's collector, and has libghul-scan.a.
LLVM_VERSION=1.27.0
RUNTIME_VERSION=64.6.0

# Where src/programs.ghul has a program's addresses start.
PROGRAM_BASE=0x8000000000

if [[ -z "${GHUL_COMPILER:-}" ]]; then
    GHUL_COMPILER="$(find_compiler)"
    is_at_least "$GHUL_COMPILER" "$COMPILER_VERSION" || { ghul install compiler --compiler-host native >&2; GHUL_COMPILER="$(find_compiler)"; }
fi

if [[ -z "${GHUL_LLVM:-}" ]]; then
    GHUL_LLVM="$(find_llvm)"
    is_at_least "$GHUL_LLVM" "$LLVM_VERSION" || { ghul install llvm >&2; GHUL_LLVM="$(find_llvm)"; }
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

# read_manifest <folder>: sets `sources` to the files that the sources in the folder's
# ghul-project.json name. An editor reads the same manifests, so what it shows is about what is
# built. Sets `fetched_libraries` to the arguments for the libraries that it depends on from other
# repositories, except the runtime, and for the names that it defines. `ghul` fetches the libraries.
read_manifest() {
    local folder options globs pattern file line
    folder="$(cd "$1" && pwd)"
    options="$(mktemp)"; globs="$(mktemp)"

    (cd "$folder" && ghul project response-file --target native --output "$options" --source-globs "$globs") >&2 ||
        { rm -f "$options" "$globs"; echo "can't read the manifest in $1" >&2; return 1; }

    sources=()
    while IFS= read -r pattern; do
        # Unquoted, because it is a pattern.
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

# find_library: sets `library` to the arguments for the runtime library, and for those that LIBRARIES
# names.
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

# compile_object <directory> <source>...: writes program.ll and program.o there, with
# ghūl's own collector.
# NO_ALLOCATE names ghūl functions that must not allocate or throw, nor reach anything that
# does, and NO_ALLOCATE_EXTERNS the assembly functions they can call. The build fails if
# they do.
# LIBRARIES names directories of the sources that are compiled as libraries, which a finalizer
# has to be in. The program's own global names don't apply in them.
# The processor is plain x86-64, because the firmware doesn't turn AVX on.
compile_object() {
    local directory="$1"; shift
    local library name
    find_library

    "$GHUL_COMPILER" --target native --no-line-tables --llvm-no-link --llvm-collector ghul \
        --llvm-output "$directory/program.ll" -o "$directory/unused" "${library[@]}" "$@" > "$directory/compile.log" 2>&1 \
        || { cat "$directory/compile.log" >&2; return 1; }

    # An interrupt overwrites the 128 bytes below the stack pointer, which LLVM
    # otherwise lets a function use.
    sed -i -E 's/^(define .*\))/\1 noredzone/' "$directory/program.ll"

    # ghul-llvm checks what has this attribute, which is meant for the collector's code.
    # Without optimization there are tests left in that can't fail, so it isn't checked.
    [[ "${OPTIMISE:-2}" == 0 ]] && local NO_ALLOCATE=
    for name in ${NO_ALLOCATE:-}; do
        grep -q "^define .*@$name(" "$directory/program.ll" || { echo "there is no function $name to check" >&2; return 1; }
        sed -i -E "/^define .*@$name\(/s/ noredzone/ noredzone noinline \"ghul-no-allocate\"/" "$directory/program.ll"
    done
    for name in ${NO_ALLOCATE_EXTERNS:-}; do
        sed -i -E "/^declare .*@$name\(/s/\)([^)]*)$/)\1 \"ghul-no-allocate\"/" "$directory/program.ll"
    done

    # The first run optimizes, and adds the list of references the collector reads.
    # Only whole-obj compiles position-independent code, and it can't be asked for with
    # that collector, so the second run only compiles. whole-obj also links in the C
    # runtime, so --keep keeps the program's own object, which is the one used. That link needs
    # what the collector calls, which only --collector=ghul would add.
    "$GHUL_LLVM" --emit=ll --collector=ghul --cpu=x86-64 "-O${OPTIMISE:-2}" -o "$directory/rooted.ll" "$directory/program.ll"
    "$GHUL_LLVM" --emit=whole-obj --keep --cpu=x86-64 "-O${OPTIMISE:-2}" --passes=verify -o "$directory/whole.o" "$directory/rooted.ll" \
        "$(dirname "$GHUL_LLVM")"/../lib/x86_64-unknown-linux-musl/libghul-scan.a
    mv "$directory/whole.o.o" "$directory/program.o"
    rm -f "$directory/whole.o" "$directory/whole.o.bc" "$directory/rooted.ll"
}

# compile_without_llvm <directory> <object>... -- <source>...: writes program.elf there, with the
# compiler's own code generator and linker. That can't check what allocates.
# CELL has the options for a cell of a session, and FILE the name to write in place of program.elf.
compile_without_llvm() {
    local directory="$1" library inputs=(); shift
    while [[ "$1" != -- ]]; do inputs+=(--native-input "$1"); shift; done
    shift
    find_library

    "$GHUL_COMPILER" --target native --x86-no-llvm --x86-no-runtime --x86-base "$PROGRAM_BASE" --llvm-collector ghul \
        --no-line-tables --optimise "${OPTIMISE:-2}" \
        ${CELL:-} "${inputs[@]}" -o "$directory/${FILE:-program.elf}" "${library[@]}" "$@" > "$directory/compile.log" 2>&1 \
        || { cat "$directory/compile.log" >&2; return 1; }
}

# build_program <directory> <folder, source or assembly>...: builds program.elf there, which the
# kernel can run. A folder stands for the sources its manifest names, and any assembly beside
# them. RTTI=1 builds format/ and connection/ in. With WITHOUT_LLVM=1, LLVM has no part in it.
# HEAP_PERCENT is how much of its memory the program's heap can take before it is collected. Leave
# it out for one that starts others, because their memory comes out of its own.
build_program() {
    local directory="$1" file object given=() all=() assembly=() objects=() sources fetched_libraries libraries_given=(); shift
    local machine="$root/machine/x86-64"
    mkdir -p "$directory"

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

    # The editor has the format for every program, but one that doesn't use it is built without.
    read_manifest "$root" || return 1
    for file in "${sources[@]}"; do
        [[ -z "${RTTI:-}" && "$file" == "$root"/@(format|connection)/* ]] || all+=("$file")
    done

    # The format uses reflection, on types marked @reflected() and those they reach.
    local libraries="common program bigint machine/x86-64/common" flags=()
    if [[ -n "${RTTI:-}" ]]; then
        libraries="$libraries format connection"
        flags=(--rtti-roots)
    fi

    for file in "$machine"/{common,program}/*.s "${assembly[@]}"; do
        object="$directory/$(basename "$file" .s).o"
        as -I "$root" --defsym PROGRAM=1 --defsym COLLECT_EVERY="${COLLECT_EVERY:-0}" --defsym HEAP_PERCENT="${HEAP_PERCENT:-0}" "$file" -o "$object"
        objects+=("$object")
    done

    if [[ -n "${WITHOUT_LLVM:-}" ]]; then
        LIBRARIES="$libraries" compile_without_llvm "$directory" "${objects[@]}" -- "${libraries_given[@]}" "${all[@]}" "${given[@]}" "${flags[@]}"
        return
    fi

    NO_ALLOCATE="Memory.take Memory.give_back Memory.allowed Console.write_text Events._milliseconds" \
    NO_ALLOCATE_EXTERNS="program_kernel_call" LIBRARIES="$libraries" \
        compile_object "$directory" "${libraries_given[@]}" "${all[@]}" "${given[@]}" "${flags[@]}"

    "$GHUL_LINK" --base "$PROGRAM_BASE" -o "$directory/program.elf" "${objects[@]}" "$directory/program.o"
}

# build_additions <directory> <program> <line>...: builds a program as the first cell of a session, and each line as one
# that the program can load while it runs: program.elf, and a file for each line named for its source. Each line can use
# the program and the lines before it. PROGRAM_BASE and what follows it, up to 256 MB, is for the program itself.
build_additions() {
    local directory="$1" cells=("$2") system=() sources file line count=0; shift 2
    CELL="--cell-link 0" WITHOUT_LLVM=1 build_program "$directory" "${cells[@]}" "$root/machine/x86-64/session/session.s" || return 1

    read_manifest "$root" || return 1
    for file in "${sources[@]}"; do
        [[ "$file" == "$root"/@(format|connection)/* ]] || system+=("$file")
    done

    for line in "$@"; do
        cells+=("$line")
        count=$((count + 1))
        LIBRARIES="common program bigint machine/x86-64/common" CELL="--cell-link $count" FILE="$(basename "$line" .ghul).elf" \
            PROGRAM_BASE="$(printf '0x%x' $((PROGRAM_BASE + 0x10000000 + count * 0x1000000)))" \
            compile_without_llvm "$directory" -- "${system[@]}" "${cells[@]}" || return 1
    done
}

# build_linux <file> <folder or source>...: builds a program for this machine. A folder stands for the
# sources its manifest names.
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
    mkdir -p "$(dirname "$file")"

    PATH="$(dirname "$GHUL_LLVM"):$PATH" "$GHUL_COMPILER" --target native --optimise "${OPTIMISE:-1}" \
        --library-source "ghul-runtime@0.0.0=$runtime" "${library[@]}" "${all[@]}" -o "$file" > "$file.log" 2>&1 \
        || { cat "$file.log" >&2; return 1; }
}
