#!/bin/sh
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
RANC="$ROOT/.install/ranc"
TESTS="$ROOT/ranlang/ranc/tests"
TMP="$ROOT/build/ranlang/ranc/tests-tmp-$$"
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT

for name in declarations body empty; do
    "$RANC" "$TESTS/$name.ran" > "$TMP/$name.out"
    cmp "$TMP/$name.out" "$TESTS/$name.out"
done

for name in err_unclosed err_params err_expr_group err_alias_eq err_line err_chained err_missing_expr err_type_paren err_ret_type err_args err_paren_sep; do
    if "$RANC" "$TESTS/$name.ran" > "$TMP/$name.out" 2> "$TMP/$name.err"; then
        echo "FAIL: $name should fail" >&2
        exit 1
    fi
    cmp "$TMP/$name.err" "$TESTS/$name.err"
done

if "$RANC" > "$TMP/usage.out" 2> "$TMP/usage.err"; then
    echo "FAIL: usage should fail" >&2
    exit 1
fi
cmp "$TMP/usage.err" "$TESTS/usage.err"

if "$RANC" "$TESTS/missing.ran" > "$TMP/io.out" 2> "$TMP/io.err"; then
    echo "FAIL: missing file should fail" >&2
    exit 1
fi
cmp "$TMP/io.err" "$TESTS/io.err"

echo "ranc tests: ok"
