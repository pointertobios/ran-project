# std 标准库构建 Makefile

include ../Makefile.common

STD_OBJS = $(BUILD_DIR)/std/src/io/file.obj $(BUILD_DIR)/std/src/core/allocator.obj $(BUILD_DIR)/std/src/mem/allocate.obj $(BUILD_DIR)/std/src/io/file_buf.obj $(BUILD_DIR)/std/src/io/stdio.obj
STD_OBJS += $(BUILD_DIR)/std/src/core/mem.obj $(BUILD_DIR)/std/src/mem/copy.obj $(BUILD_DIR)/std/src/mem/compare.obj $(BUILD_DIR)/std/src/mem/fill.obj
STD_OBJS += $(BUILD_DIR)/std/src/core/buf.obj $(BUILD_DIR)/std/src/buf.obj $(BUILD_DIR)/std/src/core/parse.obj $(BUILD_DIR)/std/src/parse.obj
STD_OBJS += $(BUILD_DIR)/std/src/core/text.obj $(BUILD_DIR)/std/src/text.obj $(BUILD_DIR)/std/src/core/unicode.obj $(BUILD_DIR)/std/src/unicode.obj $(BUILD_DIR)/std/src/process.obj
STD_CORE_OBJS = $(BUILD_DIR)/std/src/core/allocator.obj $(BUILD_DIR)/std/src/core/mem.obj $(BUILD_DIR)/std/src/core/buf.obj $(BUILD_DIR)/std/src/core/parse.obj $(BUILD_DIR)/std/src/core/text.obj $(BUILD_DIR)/std/src/core/unicode.obj

.PHONY: std std-core install clean

std: $(BUILD_DIR)/std/std.ranlib $(BUILD_DIR)/std/std.core.ranlib
std-core: $(BUILD_DIR)/std/std.core.ranlib

install: std
    cp $(BUILD_DIR)/std/std.ranlib $(INSTALL_DIR)/std.ranlib
    cp $(BUILD_DIR)/std/std.core.ranlib $(INSTALL_DIR)/std.core.ranlib

clean:
    rm -rf $(BUILD_DIR)/std

$(BUILD_DIR)/std/std.ranlib: $(STD_OBJS)
    @mkdir -p $(BUILD_DIR)/std
    $(RLD) ranlib $@ $^

$(BUILD_DIR)/std/std.core.ranlib: $(STD_CORE_OBJS)
    @mkdir -p $(BUILD_DIR)/std
    $(RLD) ranlib $@ $^

$(BUILD_DIR)/std/src/%.obj: src/%.rasm
    @mkdir -p $(BUILD_DIR)/std/src $(BUILD_DIR)/std/src/core $(BUILD_DIR)/std/src/io $(BUILD_DIR)/std/src/mem
    $(RASM) $< $@
