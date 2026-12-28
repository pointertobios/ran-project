# rasm 汇编器构建 Makefile

include ../Makefile.common

RASM_OBJS = $(BUILD_DIR)/rasm/src/main.obj
RASM_OBJS += $(BUILD_DIR)/rasm/src/front/preprocess.obj $(BUILD_DIR)/rasm/src/front/lexer.obj $(BUILD_DIR)/rasm/src/front/lookup.obj $(BUILD_DIR)/rasm/src/front/symbols.obj
RASM_OBJS += $(BUILD_DIR)/rasm/src/front/expr.obj $(BUILD_DIR)/rasm/src/front/parser.obj $(BUILD_DIR)/rasm/src/front/directives.obj $(BUILD_DIR)/rasm/src/front/actions.obj
RASM_OBJS += $(BUILD_DIR)/rasm/src/isa/tables.obj $(BUILD_DIR)/rasm/src/isa/instructions.obj $(BUILD_DIR)/rasm/src/isa/encode.obj
RASM_OBJS += $(BUILD_DIR)/rasm/src/object/poly_expr.obj $(BUILD_DIR)/rasm/src/object/elf.obj

.PHONY: rasm install clean

rasm: $(BUILD_DIR)/rasm/rasm

install: rasm
    cp $(BUILD_DIR)/rasm/rasm $(INSTALL_DIR)/rasm

clean:
    rm -rf $(BUILD_DIR)/rasm

$(BUILD_DIR)/rasm/rasm: $(RASM_OBJS) $(BUILD_DIR)/std/std.ranlib $(ELF_RAN)
    @mkdir -p $(BUILD_DIR)/rasm/src $(BUILD_DIR)/rasm/src/front $(BUILD_DIR)/rasm/src/isa $(BUILD_DIR)/rasm/src/object
    $(RLD) elf --script rasm.rld $@ $^

$(BUILD_DIR)/rasm/src/%.obj: src/%.rasm $(ELF_RAN_RASMH)
    @mkdir -p $(BUILD_DIR)/rasm/src $(BUILD_DIR)/rasm/src/front $(BUILD_DIR)/rasm/src/isa $(BUILD_DIR)/rasm/src/object
    $(RASM) --include-dir $(STD_INCLUDE_DIR) --include-dir $(ELF_INCLUDE_DIR) --include-dir $(ELF_RAN_INCLUDE_DIR) $< $@
