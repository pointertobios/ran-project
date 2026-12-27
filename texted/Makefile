# texted 文本编辑器构建 Makefile（ranlang 源码经 ranc 生成 rasm 后汇编链接）

include ../Makefile.common

RANC = $(BUILD_DIR)/ranlang/ranc/ranc
STARTUP_OBJ = $(BUILD_DIR)/ranlang/ranc/src/linux_startup.obj
TEXTED_RASM = $(BUILD_DIR)/texted/texted.rasm
TEXTED_OBJ = $(BUILD_DIR)/texted/texted.obj

.PHONY: texted install clean

texted: $(BUILD_DIR)/texted/texted

install: texted
    cp $(BUILD_DIR)/texted/texted $(INSTALL_DIR)/texted

clean:
    rm -rf $(BUILD_DIR)/texted

$(BUILD_DIR)/texted/texted: $(TEXTED_OBJ) $(STARTUP_OBJ) $(RANLANG_RLD) $(BUILD_DIR)/std/std.ranlib
    @mkdir -p $(BUILD_DIR)/texted
    $(RLD) elf --script $(RANLANG_RLD) $@ $(STARTUP_OBJ) $(TEXTED_OBJ) $(BUILD_DIR)/std/std.ranlib

$(TEXTED_OBJ): texted.ran $(RANC)
    @mkdir -p $(BUILD_DIR)/texted
    $(RANC) -o $(TEXTED_RASM) $<
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $(TEXTED_RASM) $@
$(RANLANG_RLD): ../ranlang/ranlang.rld
    @mkdir -p $(BUILD_DIR)/ranlang
    cp ../ranlang/ranlang.rld $@
