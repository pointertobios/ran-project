# texted 文本编辑器构建 Makefile

include ../Makefile.common

.PHONY: texted install clean

texted: $(BUILD_DIR)/texted/texted

install: texted
    cp $(BUILD_DIR)/texted/texted $(INSTALL_DIR)/texted

clean:
    rm -rf $(BUILD_DIR)/texted

$(BUILD_DIR)/texted/texted: $(BUILD_DIR)/texted/texted.obj $(BUILD_DIR)/std/std.ranlib
    @mkdir -p $(BUILD_DIR)/texted
    $(RLD) elf $@ $^
    chmod +x $@

$(BUILD_DIR)/texted/%.obj: %.rasm
    @mkdir -p $(BUILD_DIR)/texted
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $< $@
