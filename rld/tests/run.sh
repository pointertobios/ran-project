#!/bin/sh
set -eu

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
RASM="$ROOT/.install/rasm"
RLD="$ROOT/.install/rld"
TESTS="$ROOT/rld/tests"
TMP="$ROOT/build/rld/tests/tmp-$$"
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT

assemble() {
    "$RASM" "$TESTS/$1.rasm" "$TMP/$1.obj"
}

extract_expected() {
    assemble "$1"
    "$RLD" raw --script "$TESTS/raw_expect.rld" "$TMP/$1.raw" "$TMP/$1.obj"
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

for name in obj_a obj_b obj_gc_lib obj_extra obj_mem obj_entry obj_noload obj_align obj_badres init1 init2; do
    assemble "$name"
done
for name in expected_pair expected_init expected_small expected_two; do
    extract_expected "$name"
done

"$RLD" raw --script "$TESTS/raw_code.rld" "$TMP/pair.raw" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
cmp "$TMP/pair.raw" "$TMP/expected_pair.raw"

"$RLD" raw --script "$TESTS/raw_code.rld" "$TMP/gc.raw" "$TMP/obj_a.obj" "$TMP/obj_gc_lib.obj"
cmp "$TMP/gc.raw" "$TMP/expected_pair.raw"

"$RLD" raw --script "$TESTS/raw_discard.rld" "$TMP/discard.raw" "$TMP/obj_a.obj" "$TMP/obj_b.obj" "$TMP/obj_extra.obj"
cmp "$TMP/discard.raw" "$TMP/expected_pair.raw"

"$RLD" raw --script "$TESTS/raw_noload.rld" "$TMP/noload.raw" "$TMP/obj_noload.obj"
cmp "$TMP/noload.raw" "$TMP/expected_two.raw"

"$RLD" raw --script "$TESTS/raw_entry.rld" "$TMP/entry.raw" "$TMP/obj_entry.obj"
cmp "$TMP/entry.raw" "$TMP/expected_small.raw"

"$RLD" raw --script "$TESTS/raw_init.rld" "$TMP/init.raw" "$TMP/init1.obj" "$TMP/init2.obj"
cmp "$TMP/init.raw" "$TMP/expected_init.raw"

"$RLD" ranlib "$TMP/init.lib" "$TMP/init1.obj" "$TMP/init2.obj"
"$RLD" raw --script "$TESTS/raw_init.rld" "$TMP/init_lib.raw" "$TMP/init.lib"
cmp "$TMP/init_lib.raw" "$TMP/expected_init.raw"

"$RLD" ranlib "$TMP/pair.lib" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
"$RLD" raw --script "$TESTS/raw_code.rld" "$TMP/pair_lib.raw" "$TMP/pair.lib"
cmp "$TMP/pair_lib.raw" "$TMP/expected_pair.raw"

"$RLD" raw --script "$TESTS/raw_warn.rld" "$TMP/warn.raw" "$TMP/obj_align.obj" 2>"$TMP/warn.err"
cmp "$TMP/warn.err" "$TESTS/warn.err"
cmp "$TMP/warn.raw" "$TMP/expected_small.raw"

"$RLD" raw --script "$TESTS/raw_warn_ok.rld" "$TMP/warn_ok.raw" "$TMP/obj_align.obj" 2>"$TMP/warn_ok.err"
test ! -s "$TMP/warn_ok.err"
cmp "$TMP/warn_ok.raw" "$TMP/expected_small.raw"

"$RLD" elf --script "$TESTS/elf_basic.rld" "$TMP/basic.elf" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
chmod +x "$TMP/basic.elf"
expect_status "basic elf" 42 "$TMP/basic.elf"

"$RLD" elf --script "$TESTS/elf_mem.rld" "$TMP/mem.elf" "$TMP/obj_mem.obj"
chmod +x "$TMP/mem.elf"
expect_status "nobits and multi PT_LOAD elf" 42 "$TMP/mem.elf"

expect_error "raw without script" "$RLD" raw "$TMP/no.raw" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
expect_error "removed --entry option" "$RLD" elf --entry _start --script "$TESTS/elf_basic.rld" "$TMP/no.elf" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
expect_error "elf missing entry" "$RLD" elf --script "$TESTS/elf_noentry.rld" "$TMP/no.elf" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
expect_error "elf duplicate entry" "$RLD" elf --script "$TESTS/elf_dupentry.rld" "$TMP/no.elf" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
expect_error "raw duplicate entry" "$RLD" raw --script "$TESTS/raw_dupentry.rld" "$TMP/no.raw" "$TMP/obj_entry.obj"
expect_error "keep no match" "$RLD" raw --script "$TESTS/raw_keep_miss.rld" "$TMP/no.raw" "$TMP/obj_a.obj"
expect_error "discard no match" "$RLD" raw --script "$TESTS/raw_discard_miss.rld" "$TMP/no.raw" "$TMP/obj_a.obj"
expect_error "unmatched input section" "$RLD" raw --script "$TESTS/raw_code.rld" "$TMP/no.raw" "$TMP/obj_a.obj" "$TMP/obj_extra.obj"
expect_error "invalid alignment" "$RLD" raw --script "$TESTS/raw_align_bad.rld" "$TMP/no.raw" "$TMP/obj_a.obj"
expect_error "nobits nonzero input" "$RLD" raw --script "$TESTS/raw_nobits_bad.rld" "$TMP/no.raw" "$TMP/obj_badres.obj"
expect_error "noload before load" "$RLD" raw --script "$TESTS/raw_noload_order.rld" "$TMP/no.raw" "$TMP/obj_a.obj" "$TMP/obj_b.obj" "$TMP/obj_extra.obj"
expect_error "trailer with nobits" "$RLD" raw --script "$TESTS/raw_trailer_nobits.rld" "$TMP/no.raw" "$TMP/obj_a.obj" "$TMP/obj_b.obj"
expect_error "ranlib rejects script" "$RLD" ranlib --script "$TESTS/raw_code.rld" "$TMP/no.lib" "$TMP/obj_a.obj" "$TMP/obj_b.obj"

echo "rld tests: ok"
