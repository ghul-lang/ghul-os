# Finds the tools, and compiles ghūl to an object without the C runtime. Sourced.
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

newest() { ls -d "$@" 2>/dev/null | sort -V | tail -1; }

GHUL_COMPILER="${GHUL_COMPILER:-$(newest "$HOME"/.cache/ghul-cli/compilers/llvm/*/ghul-compiler)}"
export GHUL_LLVM="${GHUL_LLVM:-$(newest "$HOME"/.cache/ghul-native-gate/ghul-llvm/*/*/bin/ghul-llvm)}"
GHUL_RUNTIME="${GHUL_RUNTIME:-$root/../ghul-runtime}"

# compile_object <directory> <source>...: writes program.ll and program.o there, with
# ghūl's own collector.
# The processor is plain x86-64, because the firmware doesn't turn AVX on.
compile_object() {
    local directory="$1"; shift
    local version library runtime
    runtime="$(cd "$GHUL_RUNTIME" && pwd)"
    version="$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$runtime/ghul-project.json" | head -1)"
    mapfile -t library < <(find "$runtime/ghul-core/src" "$runtime/ghul-runtime/src" -name '*.ghul' | sort)

    "$GHUL_COMPILER" --target native --no-line-tables --llvm-no-link --llvm-collector ghul \
        --llvm-output "$directory/program.ll" -o "$directory/unused" \
        --library-source "ghul-runtime@${version:-63.0.0}=$runtime" "${library[@]}" "$@" > "$directory/compile.log" 2>&1 \
        || { cat "$directory/compile.log" >&2; return 1; }

    # An interrupt overwrites the 128 bytes below the stack pointer, which LLVM
    # otherwise lets a function use.
    sed -i -E 's/^(define .*\))/\1 noredzone/' "$directory/program.ll"

    # The first run optimizes, and adds the list of references the collector reads.
    # Only whole-obj compiles position-independent code, and it can't be asked for with
    # that collector, so the second run only compiles. whole-obj also links in the C
    # runtime, so --keep keeps the program's own object, which is the one used.
    "$GHUL_LLVM" --emit=ll --collector=ghul --cpu=x86-64 "-O${OPTIMISE:-2}" -o "$directory/rooted.ll" "$directory/program.ll"
    "$GHUL_LLVM" --emit=whole-obj --keep --cpu=x86-64 "-O${OPTIMISE:-2}" --passes=verify -o "$directory/whole.o" "$directory/rooted.ll"
    mv "$directory/whole.o.o" "$directory/program.o"
    rm -f "$directory/whole.o" "$directory/whole.o.bc" "$directory/rooted.ll"
}
