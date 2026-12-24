# Finds the tools, and compiles ghūl to an object without the C runtime. Sourced.
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

newest() { ls -d "$@" 2>/dev/null | sort -V | tail -1; }

GHUL_COMPILER="${GHUL_COMPILER:-$(newest "$HOME"/.cache/ghul-cli/compilers/llvm/*/ghul-compiler)}"
export GHUL_LLVM="${GHUL_LLVM:-$(newest "$HOME"/.cache/ghul-native-gate/ghul-llvm/*/*/bin/ghul-llvm)}"
GHUL_LINK="${GHUL_LINK:-$root/../ghul-link/command/out/native/ghul-link}"
GHUL_RUNTIME="${GHUL_RUNTIME:-$root/../ghul-runtime}"

# compile_object <directory> <source>...: writes program.ll and program.o there, with
# ghūl's own collector.
# NO_ALLOCATE names ghūl functions that must not allocate or throw, nor reach anything that
# does, and NO_ALLOCATE_EXTERNS the assembly functions they can call. The build fails if
# they do.
# LIBRARIES names directories of the sources that are compiled as libraries, which a finalizer
# has to be in.
# The processor is plain x86-64, because the firmware doesn't turn AVX on.
compile_object() {
    local directory="$1"; shift
    local version library runtime
    runtime="$(cd "$GHUL_RUNTIME" && pwd)"
    version="$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$runtime/ghul-project.json" | head -1)"
    mapfile -t library < <(find "$runtime/ghul-core/src" "$runtime/ghul-runtime/src" -name '*.ghul' | sort)

    local name
    for name in ${LIBRARIES:-}; do
        library+=(--library-source "${name//\//-}@0.0.0=$root/$name")
    done

    "$GHUL_COMPILER" --target native --no-line-tables --llvm-no-link --llvm-collector ghul \
        --llvm-output "$directory/program.ll" -o "$directory/unused" \
        --library-source "ghul-runtime@${version:-63.0.0}=$runtime" "${library[@]}" "$@" > "$directory/compile.log" 2>&1 \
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
    # runtime, so --keep keeps the program's own object, which is the one used.
    "$GHUL_LLVM" --emit=ll --collector=ghul --cpu=x86-64 "-O${OPTIMISE:-2}" -o "$directory/rooted.ll" "$directory/program.ll"
    "$GHUL_LLVM" --emit=whole-obj --keep --cpu=x86-64 "-O${OPTIMISE:-2}" --passes=verify -o "$directory/whole.o" "$directory/rooted.ll"
    mv "$directory/whole.o.o" "$directory/program.o"
    rm -f "$directory/whole.o" "$directory/whole.o.bc" "$directory/rooted.ll"
}

# build_program <directory> <source or assembly>...: builds program.elf there, which the
# kernel can run. It is linked where src/programs.ghul has a program's addresses start.
build_program() {
    local directory="$1" file object sources=() assembly=() objects=(); shift
    local machine="$root/machine/x86-64"
    mkdir -p "$directory"

    for file in "$@"; do
        if [[ "$file" == *.s ]]; then assembly+=("$file"); else sources+=("$file"); fi
    done

    # The format uses reflection, on types marked @reflected() and those they reach.
    local libraries="common program machine/x86-64/common" flags=()
    if [[ -n "${RTTI:-}" ]]; then
        libraries="$libraries format connection"
        flags=(--rtti-roots)
        sources+=("$root"/{format,connection}/*.ghul)
    fi

    NO_ALLOCATE="Memory.take Memory.give_back Memory.allowed Console.write_text Events._milliseconds" \
    NO_ALLOCATE_EXTERNS="program_kernel_call" LIBRARIES="$libraries" \
        compile_object "$directory" "$root"/{common,program}/*.ghul "$machine"/common/*.ghul "${sources[@]}" "${flags[@]}"

    for file in "$machine"/{common,program}/*.s "${assembly[@]}"; do
        object="$directory/$(basename "$file" .s).o"
        as --defsym PROGRAM=1 --defsym COLLECT_EVERY="${COLLECT_EVERY:-0}" "$file" -o "$object"
        objects+=("$object")
    done

    "$GHUL_LINK" --base 0x8000000000 -o "$directory/program.elf" "${objects[@]}" "$directory/program.o"
}

# build_linux <file> <source>...: builds a program for this machine.
build_linux() {
    local file="$1" runtime library; shift
    runtime="$(cd "$GHUL_RUNTIME" && pwd)"
    mapfile -t library < <(find "$runtime/ghul-core/src" "$runtime/ghul-runtime/src" -name '*.ghul' | sort)
    mkdir -p "$(dirname "$file")"

    PATH="$(dirname "$GHUL_LLVM"):$PATH" "$GHUL_COMPILER" --target native --optimise "${OPTIMISE:-1}" \
        --library-source "ghul-runtime@0.0.0=$runtime" "${library[@]}" "$@" -o "$file" > "$file.log" 2>&1 \
        || { cat "$file.log" >&2; return 1; }
}
