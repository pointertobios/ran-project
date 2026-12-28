# ranc 编译器构建 Makefile

include ../../Makefile.common

RANC_CG_HDRS = src/cg_defs.rasmh src/cg_out.rasmh src/cg_types.rasmh src/cg_vars.rasmh src/cg_util.rasmh src/cg_typeops.rasmh src/cg_expr.rasmh src/cg_ops.rasmh src/cg_stmt.rasmh src/cg_func.rasmh
RANC_OBJS = $(BUILD_DIR)/ranlang/ranc/src/output.obj $(BUILD_DIR)/ranlang/ranc/src/print.obj $(BUILD_DIR)/ranlang/ranc/src/codegen.obj $(BUILD_DIR)/ranlang/ranc/src/export_tree.obj $(BUILD_DIR)/ranlang/ranc/src/ranc.obj
RANC_STARTUP = $(BUILD_DIR)/ranlang/ranc/src/linux_startup.obj

.PHONY: ranc ranc-install ranc-test ranc-clean

ranc: $(BUILD_DIR)/ranlang/ranc/ranc $(RANC_STARTUP)

ranc-install: ranc libran-install
    cp $(BUILD_DIR)/ranlang/ranc/ranc $(INSTALL_DIR)/ranc
    cp $(RANC_STARTUP) $(INSTALL_DIR)/linux_startup.obj
    cp $(RANLANG_RLD) $(INSTALL_DIR)/ranlang.rld

ranc-test: ranc-install
    sh tests/run.sh

ranc-clean:
    rm -rf $(BUILD_DIR)/ranlang/ranc
    rm -f $(RANLANG_RLD)

$(BUILD_DIR)/ranlang/ranc/ranc: $(RANC_OBJS) $(RANLANG_RLD) $(BUILD_DIR)/ranlang/libran/libran.ranlib $(BUILD_DIR)/std/std.ranlib
    @mkdir -p $(BUILD_DIR)/ranlang/ranc
    $(RLD) elf --script $(RANLANG_RLD) $@ $(RANC_OBJS) $(BUILD_DIR)/ranlang/libran/libran.ranlib $(BUILD_DIR)/std/std.ranlib

$(BUILD_DIR)/ranlang/ranc/src/%.obj: src/%.rasm ../libran/src/defs.rasmh
    @mkdir -p $(BUILD_DIR)/ranlang/ranc/src
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $< $@

$(BUILD_DIR)/ranlang/ranc/src/codegen.obj: src/codegen.rasm ../libran/src/defs.rasmh $(RANC_CG_HDRS)
    @mkdir -p $(BUILD_DIR)/ranlang/ranc/src
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $< $@

$(RANLANG_RLD): ../ranlang.rld
    @mkdir -p $(BUILD_DIR)/ranlang
    cp ../ranlang.rld $@
