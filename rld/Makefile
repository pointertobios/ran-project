# rld 链接器构建 Makefile

include ../Makefile.common

RLD_OBJS = $(BUILD_DIR)/rld/src/rld.obj $(BUILD_DIR)/rld/src/io.obj $(BUILD_DIR)/rld/src/util.obj $(BUILD_DIR)/rld/src/object.obj $(BUILD_DIR)/rld/src/symbols.obj $(BUILD_DIR)/rld/src/reloc.obj $(BUILD_DIR)/rld/src/layout.obj $(BUILD_DIR)/rld/src/ranlib.obj $(BUILD_DIR)/rld/src/elf.obj

.PHONY: rld install test clean

rld: $(BUILD_DIR)/rld/rld

install: rld
    cp $(BUILD_DIR)/rld/rld $(INSTALL_DIR)/rld

test: install
    ./tests/run.sh

clean:
    rm -rf $(BUILD_DIR)/rld

$(BUILD_DIR)/rld/rld: $(RLD_OBJS) $(BUILD_DIR)/std/std.ranlib
    @mkdir -p $(BUILD_DIR)/rld
    $(RLD) elf $@ $^
    chmod +x $@

$(BUILD_DIR)/rld/src/%.obj: src/%.rasm
    @mkdir -p $(BUILD_DIR)/rld/src
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $< $@
