# rmake 构建 Makefile（ranlang 源码经 ranc 生成 rasm 后汇编链接）

include ../Makefile.common

STARTUP_OBJ = $(BUILD_DIR)/ranlang/ranc/src/linux_startup.obj
RMAKE_RASM = $(BUILD_DIR)/rmake/rmake.rasm
RMAKE_OBJ = $(BUILD_DIR)/rmake/rmake.obj
RMAKE_SRC = rmake.ran std.ran ranlang.ran types.ran base.ran buffers.ran state.ran records.ran variables.ran context.ran rules.ran parse.ran build.ran

.PHONY: rmake install clean

rmake: $(BUILD_DIR)/rmake/rmake

install: rmake
    cp $(BUILD_DIR)/rmake/rmake $(INSTALL_DIR)/rmake.tmp
    mv -f $(INSTALL_DIR)/rmake.tmp $(INSTALL_DIR)/rmake

clean:
    rm -rf $(BUILD_DIR)/rmake

$(BUILD_DIR)/rmake/rmake: $(RMAKE_OBJ) $(STARTUP_OBJ) $(RANLANG_RLD) $(BUILD_DIR)/std/std.ranlib
    @mkdir -p $(BUILD_DIR)/rmake
    $(RLD) elf --script $(RANLANG_RLD) $@ $(STARTUP_OBJ) $(RMAKE_OBJ) $(BUILD_DIR)/std/std.ranlib

$(RMAKE_OBJ): $(RMAKE_SRC) $(RANC)
    @mkdir -p $(BUILD_DIR)/rmake
    $(RANC) -o $(RMAKE_RASM) rmake.ran
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $(RMAKE_RASM) $@

$(RANLANG_RLD): ../ranlang/ranlang.rld
    @mkdir -p $(BUILD_DIR)/ranlang
    cp ../ranlang/ranlang.rld $@
