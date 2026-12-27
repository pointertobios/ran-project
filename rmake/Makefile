# rmake 构建 Makefile

include ../Makefile.common

.PHONY: rmake install clean

rmake: $(BUILD_DIR)/rmake/rmake

install: rmake
    cp $(BUILD_DIR)/rmake/rmake $(INSTALL_DIR)/rmake.tmp
    mv -f $(INSTALL_DIR)/rmake.tmp $(INSTALL_DIR)/rmake

clean:
    rm -rf $(BUILD_DIR)/rmake

$(BUILD_DIR)/rmake/rmake: $(BUILD_DIR)/rmake/rmake.obj $(BUILD_DIR)/std/std.ranlib
    @mkdir -p $(BUILD_DIR)/rmake
    $(RLD) elf --script rmake.rld $@ $^

$(BUILD_DIR)/rmake/%.obj: src/%.rasm
    @mkdir -p $(BUILD_DIR)/rmake
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $< $@
