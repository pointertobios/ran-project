# ranc 编译器构建 Makefile

include ../../Makefile.common

RANC_OBJS = $(BUILD_DIR)/ranlang/ranc/src/output.obj $(BUILD_DIR)/ranlang/ranc/src/print.obj $(BUILD_DIR)/ranlang/ranc/src/ranc.obj

.PHONY: ranc ranc-install ranc-test ranc-clean

ranc: $(BUILD_DIR)/ranlang/ranc/ranc

ranc-install: ranc libran-install
    cp $(BUILD_DIR)/ranlang/ranc/ranc $(INSTALL_DIR)/ranc

ranc-test: ranc-install
    sh tests/run.sh

ranc-clean:
    rm -rf $(BUILD_DIR)/ranlang/ranc

$(BUILD_DIR)/ranlang/ranc/ranc: $(RANC_OBJS) $(BUILD_DIR)/ranlang/libran/libran.ranlib $(BUILD_DIR)/std/std.ranlib
    @mkdir -p $(BUILD_DIR)/ranlang/ranc
    $(RLD) elf $@ $^

$(BUILD_DIR)/ranlang/ranc/src/%.obj: src/%.rasm ../libran/src/defs.rasmh
    @mkdir -p $(BUILD_DIR)/ranlang/ranc/src
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $< $@
