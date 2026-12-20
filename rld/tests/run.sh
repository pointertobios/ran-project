#!/bin/sh
set -eu

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p "$ROOT/build/rld/tests"
TMP="$ROOT/build/rld/tests/tmp-$$"
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT

RASM="$ROOT/.install/rasm"
RLD="$ROOT/.install/rld"
TESTS="$ROOT/rld/tests"

assemble() {
    "$RASM" "$TESTS/$1.rasm" "$TMP/$1.obj"
}

extract_raw() {
    "$RASM" "$TESTS/$1.rasm" "$TMP/$1_wrap.obj"
    "$RLD" raw "$TMP/$1.obj" "$TMP/$1_wrap.obj"
}

expect_error() {
    label=$1
    shift
    if "$@" >"$TMP/error.out" 2>&1; then
        echo "FAIL: $label" >&2
        exit 1
    fi
}

expect_status() {
    label=$1
    want=$2
    bin=$3
    set +e
    "$bin"
    got=$?
    set -e
    if [ "$got" -ne "$want" ]; then
        echo "FAIL: $label (got $got, want $want)" >&2
        exit 1
    fi
}

for name in expected_pair_raw expected_cont_raw expected_default_raw expected_elf_abs_raw expected_reloc_raw expected_gc_raw expected_unref_raw expected_preserve_raw expected_jump_raw expected_poly_raw \
            raw_bad_addr raw_dup_sym raw_overlap raw_bad_len raw_overlap_sym; do
    extract_raw "$name"
done

for name in obj_a obj_b obj_cont_a obj_cont_b obj_default_entry obj_entry obj_elf_abs obj_reloc obj_gc_main obj_gc_lib obj_unref obj_preserve obj_jump obj_poly; do
    assemble "$name"
done

"$RLD" raw "$TMP/pair.raw" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
cmp "$TMP/pair.raw" "$TMP/expected_pair_raw.obj"
"$RLD" raw "$TMP/cont.raw" "$TMP/obj_cont_a.obj" "$TMP/obj_cont_b.obj"
cmp "$TMP/cont.raw" "$TMP/expected_cont_raw.obj"

"$RLD" raw "$TMP/default.raw" "$TMP/obj_default_entry.obj"
cmp "$TMP/default.raw" "$TMP/expected_default_raw.obj"

"$RLD" raw "$TMP/elf_abs.raw" "$TMP/obj_elf_abs.obj"
cmp "$TMP/elf_abs.raw" "$TMP/expected_elf_abs_raw.obj"

"$RLD" raw "$TMP/reloc.raw" "$TMP/obj_reloc.obj"
cmp "$TMP/reloc.raw" "$TMP/expected_reloc_raw.obj"

"$RLD" raw "$TMP/gc.raw" "$TMP/obj_gc_main.obj" "$TMP/obj_gc_lib.obj"
cmp "$TMP/gc.raw" "$TMP/expected_gc_raw.obj"

"$RLD" raw "$TMP/unref.raw" "$TMP/obj_unref.obj"
cmp "$TMP/unref.raw" "$TMP/expected_unref_raw.obj"

"$RLD" raw "$TMP/preserve.raw" "$TMP/obj_preserve.obj"
cmp "$TMP/preserve.raw" "$TMP/expected_preserve_raw.obj"

"$RLD" raw "$TMP/jump.raw" "$TMP/obj_jump.obj"
cmp "$TMP/jump.raw" "$TMP/expected_jump_raw.obj"
"$RLD" raw "$TMP/poly.raw" "$TMP/obj_poly.obj"
cmp "$TMP/poly.raw" "$TMP/expected_poly_raw.obj"

"$RLD" ranlib "$TMP/jump.lib" "$TMP/obj_jump.obj"
"$RLD" raw "$TMP/jump_lib.raw" "$TMP/jump.lib"
cmp "$TMP/jump_lib.raw" "$TMP/expected_jump_raw.obj"

"$RLD" ranlib "$TMP/jump_mix.lib" "$TMP/obj_jump.obj" "$TMP/obj_b.obj"
"$RLD" raw "$TMP/jump_mix.raw" "$TMP/jump_mix.lib"
cmp "$TMP/jump_mix.raw" "$TMP/expected_jump_raw.obj"
"$RLD" ranlib "$TMP/poly.lib" "$TMP/obj_poly.obj"
"$RLD" raw "$TMP/poly_lib.raw" "$TMP/poly.lib"
cmp "$TMP/poly_lib.raw" "$TMP/expected_poly_raw.obj"

"$RLD" ranlib "$TMP/pair.lib" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
"$RLD" raw "$TMP/pair_lib.raw" "$TMP/pair.lib"
cmp "$TMP/pair_lib.raw" "$TMP/expected_pair_raw.obj"

"$RLD" ranlib "$TMP/gc.lib" "$TMP/obj_gc_lib.obj"
"$RLD" raw "$TMP/gc_lib.raw" "$TMP/obj_gc_main.obj" "$TMP/gc.lib"
cmp "$TMP/gc_lib.raw" "$TMP/expected_gc_raw.obj"

"$RLD" elf "$TMP/pair.elf" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
"$RLD" elf "$TMP/default.elf" "$TMP/obj_default_entry.obj"
"$RLD" elf "$TMP/elf_abs.elf" "$TMP/obj_elf_abs.obj"
"$RLD" elf --entry my_entry "$TMP/entry.elf" "$TMP/obj_entry.obj"
"$RLD" elf "$TMP/gc.elf" "$TMP/obj_gc_main.obj" "$TMP/obj_gc_lib.obj"
"$RLD" elf "$TMP/gc_lib.elf" "$TMP/obj_gc_main.obj" "$TMP/gc.lib"
"$RLD" elf "$TMP/pair_lib.elf" "$TMP/pair.lib"
"$RLD" elf "$TMP/poly.elf" "$TMP/obj_poly.obj"
chmod +x "$TMP/pair.elf" "$TMP/default.elf" "$TMP/elf_abs.elf" "$TMP/entry.elf" \
    "$TMP/gc.elf" "$TMP/gc_lib.elf" "$TMP/pair_lib.elf"

expect_status "pair elf" 42 "$TMP/pair.elf"
expect_status "default entry elf" 7 "$TMP/default.elf"
expect_status "elf base absolute reloc" 77 "$TMP/elf_abs.elf"
expect_status "custom entry elf" 5 "$TMP/entry.elf"
expect_status "gc elf" 42 "$TMP/gc.elf"
expect_status "gc via ranlib elf" 42 "$TMP/gc_lib.elf"
expect_status "pair via ranlib elf" 42 "$TMP/pair_lib.elf"

expect_error "missing default entry" "$RLD" elf "$TMP/noentry.elf" "$TMP/obj_entry.obj"
expect_error "raw with --entry" "$RLD" raw --entry my_entry "$TMP/noentry.bin" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
expect_error "ranlib with --entry" "$RLD" ranlib --entry my_entry "$TMP/noentry.lib" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
expect_error "ranlib duplicate global" "$RLD" ranlib "$TMP/dup.lib" "$TMP/obj_b.obj" "$TMP/obj_b.obj"
expect_error "ranlib duplicate local" "$RLD" ranlib "$TMP/dup_local.lib" "$TMP/obj_reloc.obj" "$TMP/obj_reloc.obj"
expect_error "undefined symbol" "$RLD" elf "$TMP/undef.elf" "$TMP/obj_a.obj"
expect_error "duplicate global symbol" "$RLD" elf "$TMP/dup.elf" "$TMP/obj_b.obj" "$TMP/obj_b.obj"
expect_error "export offset out of image" "$RLD" raw "$TMP/bad_addr.bin" "$TMP/raw_bad_addr.obj"
expect_error "duplicate local export" "$RLD" raw "$TMP/dup_sym.bin" "$TMP/raw_dup_sym.obj"
expect_error "overlapping reloc" "$RLD" raw "$TMP/overlap.bin" "$TMP/raw_overlap.obj"
expect_error "symbol length out of image" "$RLD" raw "$TMP/bad_len.bin" "$TMP/raw_bad_len.obj"
expect_error "overlapping symbol ranges" "$RLD" raw "$TMP/overlap_sym.bin" "$TMP/raw_overlap_sym.obj"
expect_error "elf address jump" "$RLD" elf "$TMP/jump.elf" "$TMP/obj_jump.obj"
expect_error "elf address jump via ranlib" "$RLD" elf "$TMP/jump_mix.elf" "$TMP/jump_mix.lib"
expect_error "extern in constant expression" "$RASM" "$TESTS/neg_extern_const.rasm" "$TMP/neg_extern_const.obj"
expect_error "reserve undefined symbol" "$RASM" "$TESTS/neg_reserve_undef.rasm" "$TMP/neg_reserve_undef.obj"
expect_error "symbol multiply" "$RASM" "$TESTS/neg_sym_mul.rasm" "$TMP/neg_sym_mul.obj"
expect_error "symbol division" "$RASM" "$TESTS/neg_sym_div.rasm" "$TMP/neg_sym_div.obj"

echo "rld tests: ok"
