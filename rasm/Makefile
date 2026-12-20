# rasm 汇编器构建 Makefile

include ../Makefile.common

RASM_OBJS = $(BUILD_DIR)/rasm/src/rasm.obj $(BUILD_DIR)/rasm/src/preprocess.obj $(BUILD_DIR)/rasm/src/front.obj $(BUILD_DIR)/rasm/src/encode.obj $(BUILD_DIR)/rasm/src/actions.obj $(BUILD_DIR)/rasm/src/parser.obj $(BUILD_DIR)/rasm/src/object.obj $(BUILD_DIR)/rasm/src/directives.obj $(BUILD_DIR)/rasm/src/instructions.obj $(BUILD_DIR)/rasm/src/tables.obj

.PHONY: rasm install clean

rasm: $(BUILD_DIR)/rasm/rasm

install: rasm
    cp $(BUILD_DIR)/rasm/rasm $(INSTALL_DIR)/rasm

clean:
    rm -rf $(BUILD_DIR)/rasm

$(BUILD_DIR)/rasm/rasm: $(RASM_OBJS) $(BUILD_DIR)/std/std.ranlib
    @mkdir -p $(BUILD_DIR)/rasm
    $(RLD) elf $@ $^
    chmod +x $@

$(BUILD_DIR)/rasm/src/%.obj: src/%.rasm
    @mkdir -p $(BUILD_DIR)/rasm/src
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $< $@
