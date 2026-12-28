#!/bin/sh
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
RANC="$ROOT/.install/ranc"
RASM="$ROOT/.install/rasm"
RLD="$ROOT/.install/rld"
RANLANG_RLD="$ROOT/.install/ranlang.rld"
TESTS="$ROOT/ranlang/ranc/tests"
TMP="$ROOT/build/ranlang/ranc/tests-tmp-$$"
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT

POSITIVES="declarations body empty paths expr_types mut_ptr_ref assign_ref tuple_index mut_eval call_args fn_type loops ptr_arith tuple_assign let_mut_hint cast nullptr char_ops ptr_eq str_ops return_stmt let_ref_hint array_ops array_access array_degrade calling_conv modules enum match"

for name in $POSITIVES; do
    "$RANC" --verbose-ast -o "$TMP/$name.ast.rasm" "$TESTS/$name.ran" > "$TMP/$name.out"
    cmp "$TMP/$name.out" "$TESTS/$name.out"
done

for name in $POSITIVES; do
    "$RANC" -o "$TMP/$name.rasm" "$TESTS/$name.ran"
    "$RASM" "$TMP/$name.rasm" "$TMP/$name.obj"
done
"$RLD" elf --script "$RANLANG_RLD" "$TMP/calling_conv.bin" "$ROOT/.install/linux_startup.obj" "$TMP/calling_conv.obj"
if "$TMP/calling_conv.bin"; then rc=0; else rc=$?; fi
if [ "$rc" -ne 6 ]; then
    echo "FAIL: linux_startup run returned $rc" >&2
    exit 1
fi

"$RANC" -o "$TMP/filemods.rasm" "$TESTS/filemods.ran"
"$RASM" "$TMP/filemods.rasm" "$TMP/filemods.obj"
"$RLD" elf --script "$RANLANG_RLD" "$TMP/filemods.bin" "$ROOT/.install/linux_startup.obj" "$TMP/filemods.obj"
if "$TMP/filemods.bin"; then rc=0; else rc=$?; fi
if [ "$rc" -ne 10 ]; then
    echo "FAIL: file modules run returned $rc" >&2
    exit 1
fi

"$RANC" -o "$TMP/enum.rasm" "$TESTS/enum.ran"
"$RASM" "$TMP/enum.rasm" "$TMP/enum.obj"
"$RLD" elf --script "$RANLANG_RLD" "$TMP/enum.bin" "$ROOT/.install/linux_startup.obj" "$TMP/enum.obj"
if "$TMP/enum.bin"; then rc=0; else rc=$?; fi
if [ "$rc" -ne 0 ]; then
    echo "FAIL: enum run returned $rc" >&2
    exit 1
fi
"$RANC" -o "$TMP/match.rasm" "$TESTS/match.ran"
"$RASM" "$TMP/match.rasm" "$TMP/match.obj"
"$RLD" elf --script "$RANLANG_RLD" "$TMP/match.bin" "$ROOT/.install/linux_startup.obj" "$TMP/match.obj"
if "$TMP/match.bin"; then rc=0; else rc=$?; fi
if [ "$rc" -ne 17 ]; then
    echo "FAIL: match run returned $rc" >&2
    exit 1
fi

"$RANC" -o "$TMP/array_bounds.rasm" "$TESTS/array_bounds.ran"
"$RASM" "$TMP/array_bounds.rasm" "$TMP/array_bounds.obj"
"$RLD" elf --script "$RANLANG_RLD" "$TMP/array_bounds.bin" "$ROOT/.install/linux_startup.obj" "$TMP/array_bounds.obj"
if "$TMP/array_bounds.bin"; then rc=0; else rc=$?; fi
if [ "$rc" -ne 30 ]; then
    echo "FAIL: array bounds run returned $rc" >&2
    exit 1
fi

"$RANC" -o "$TMP/array_panic.rasm" "$TESTS/array_panic.ran"
"$RASM" "$TMP/array_panic.rasm" "$TMP/array_panic.obj"
"$RLD" elf --script "$RANLANG_RLD" "$TMP/array_panic.bin" "$ROOT/.install/linux_startup.obj" "$TMP/array_panic.obj"
if "$TMP/array_panic.bin" > "$TMP/array_panic.out" 2> "$TMP/array_panic.err"; then rc=0; else rc=$?; fi
if [ "$rc" -ne 1 ]; then
    echo "FAIL: array panic run returned $rc" >&2
    exit 1
fi
cmp "$TMP/array_panic.err" "$TESTS/array_panic.err"

"$RANC" -o "$TMP/str_copy.rasm" "$TESTS/str_copy.ran"
"$RASM" "$TMP/str_copy.rasm" "$TMP/str_copy.obj"
"$RLD" elf --script "$RANLANG_RLD" "$TMP/str_copy.bin" "$ROOT/.install/linux_startup.obj" "$TMP/str_copy.obj"
if "$TMP/str_copy.bin"; then rc=0; else rc=$?; fi
if [ "$rc" -ne 42 ]; then
    echo "FAIL: str copy run returned $rc" >&2
    exit 1
fi

"$RANC" --output "$TMP/cast.long.rasm" "$TESTS/cast.ran" > "$TMP/cast.long.out"
if [ -s "$TMP/cast.long.out" ]; then
    echo "FAIL: plain run should not output" >&2
    exit 1
fi
cmp "$TMP/cast.long.rasm" "$TMP/cast.rasm"

"$RANC" --export-tree "$TMP/export_tree.tree" -o "$TMP/export_tree.rasm" "$TESTS/export_tree.ran"
"$RANC" --export-rasmh "$TMP/export_tree.rasmh" -o "$TMP/export_tree_rasmh.rasm" "$TESTS/export_tree.ran"
cmp "$TMP/export_tree.rasmh" "$TESTS/export_tree.rasmh"
"$RANC" --verbose-ast --import-tree "$TMP/export_tree.tree" -o "$TMP/export_tree_use.rasm" "$TESTS/export_tree_use.ran" > "$TMP/export_tree_use.out"
cmp "$TMP/export_tree_use.out" "$TESTS/export_tree_use.out"
"$RASM" "$TMP/export_tree_use.rasm" "$TMP/export_tree_use.obj"

if "$RANC" --import-tree "$TMP/missing.tree" -o "$TMP/badtree.rasm" "$TESTS/empty.ran" > "$TMP/badtree.out" 2> "$TMP/badtree.err"; then
    echo "FAIL: missing tree should fail" >&2
    exit 1
fi

if "$RANC" "$TESTS/empty.ran" > "$TMP/noout.out" 2> "$TMP/noout.err"; then
    echo "FAIL: missing output option should fail" >&2
    exit 1
fi
cmp "$TMP/noout.err" "$TESTS/usage.err"

for name in err_enum_nested err_enum_variant_payload err_enum_dup_variant err_enum_mismatch err_enum_unknown_variant err_enum_discriminant_syntax err_enum_discriminant_range err_enum_discriminant_implicit_range err_enum_duplicate_discriminant err_mod_private err_mod_unresolved err_mod_missing_file err_unclosed err_params err_expr_group err_alias_eq err_line err_chained err_missing_expr err_type_sep err_ret_type err_args err_paren_sep err_unknown_type err_dup_type err_cycle_alias err_dup_decl err_type_order err_super_root err_path_dangling err_extern_root_path err_path_local_scope err_if_cond err_if_branch err_op_int err_op_bool err_type_mismatch err_shift_usize err_call_count err_not_callable err_bad_suffix err_deref_ref err_deref_mut err_let_mut err_ret_mut err_ret_ref err_mut_mut err_type_prefix err_dot_non_tuple err_dot_index err_dot_index_suffix err_dot_range err_mut_duplicate err_mut_ref_chain err_deref_ptr_mut err_mut_ref err_mut_ref_alias err_mut_ref_paren err_assign_nonmut err_assign_expr err_assign_call err_assign_immref err_assign_ptr err_assign_type err_assign_deref_imm err_assign_fn err_mut_duplicate_alias err_call_arg_mut err_call_arg_ref err_call_arg_type err_call_arg_nested err_unknown_name err_call_unknown err_fn_type_lparen err_fn_type_sep err_fn_type_ret err_call_ptr_nonfunc err_break_outside err_continue_outside err_break_fn err_for_cond err_while_cond err_for_scope err_while_scope err_for_semi err_while_brace err_ptr_add err_assign_tuple_nonmut err_cast_ptr_ptr err_cast_int_ptr err_cast_ptr_int err_cast_bool err_cast_ref err_cast_missing_type err_nullptr_i32 err_nullptr_ref err_nullptr_deref err_nullptr_cast err_nullptr_var_ptr err_char_cast_i32 err_char_cast_to_char err_char_eq_int err_char_lt err_char_plus_char err_char_int_sub err_ptr_eq_mismatch err_ptr_eq_int err_ptr_lt err_null_eq_int err_str_cast_i32 err_str_cast_usize err_str_cast_to_str err_str_cast_mut_i32 err_str_cast_ptr_u8 err_str_cast_tuple_bad err_str_sizeof_type err_str_sizeof_expr err_str_sizeof_tuple err_return_type err_return_no_expr err_return_value_unit err_return_semicolon err_array_elem_type err_array_len_mismatch err_array_len_literal err_array_type_semi err_array_expr_sep err_index_nonarray err_index_signed err_index_range err_index_range_zero err_array_cast_mut err_array_cast_imm err_array_cast_elem err_index_assign_imm err_index_extra err_array_upgrade err_bad_conv err_fn_conv_mismatch err_mod_dup_import err_mod_import_conflict err_mod_ambiguous err_bad_conv_type; do
    if "$RANC" -o "$TMP/$name.rasm" "$TESTS/$name.ran" > "$TMP/$name.out" 2> "$TMP/$name.err"; then
        echo "FAIL: $name should fail" >&2
        exit 1
    fi
    cmp "$TMP/$name.err" "$TESTS/$name.err"
done

for name in err_match_non_enum err_match_pattern_type err_match_unknown_pattern err_match_duplicate err_match_duplicate_wildcard err_match_exhaustive err_match_arrow err_match_brace err_match_comma; do
    if "$RANC" -o "$TMP/$name.rasm" "$TESTS/$name.ran" > "$TMP/$name.out" 2> "$TMP/$name.err"; then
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

if "$RANC" -o > "$TMP/usage2.out" 2> "$TMP/usage2.err"; then
    echo "FAIL: missing output path should fail" >&2
    exit 1
fi
cmp "$TMP/usage2.err" "$TESTS/usage.err"

if "$RANC" -o "$TMP/missing.rasm" "$TESTS/missing.ran" > "$TMP/io.out" 2> "$TMP/io.err"; then
    echo "FAIL: missing file should fail" >&2
    exit 1
fi
cmp "$TMP/io.err" "$TESTS/io.err"

echo "ranc tests: ok"
