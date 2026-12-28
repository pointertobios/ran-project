# rld 链接器构建 Makefile

include ../Makefile.common

RLD_OBJS = $(BUILD_DIR)/rld/src/main.obj $(BUILD_DIR)/rld/src/io.obj $(BUILD_DIR)/rld/src/util.obj $(BUILD_DIR)/rld/src/model.obj
RLD_OBJS += $(BUILD_DIR)/rld/src/elf/object.obj $(BUILD_DIR)/rld/src/elf/symbols.obj
RLD_OBJS += $(BUILD_DIR)/rld/src/script/expr.obj $(BUILD_DIR)/rld/src/script/parse.obj
RLD_OBJS += $(BUILD_DIR)/rld/src/link/match.obj $(BUILD_DIR)/rld/src/link/gc.obj $(BUILD_DIR)/rld/src/link/layout.obj $(BUILD_DIR)/rld/src/link/resolve.obj
RLD_OBJS += $(BUILD_DIR)/rld/src/output/raw.obj $(BUILD_DIR)/rld/src/output/elf.obj $(BUILD_DIR)/rld/src/output/ranlib.obj

.PHONY: rld install test clean

rld: $(BUILD_DIR)/rld/rld

install: rld
    cp $(BUILD_DIR)/rld/rld $(INSTALL_DIR)/rld

test: install
    ./tests/run.sh

clean:
    rm -rf $(BUILD_DIR)/rld

$(BUILD_DIR)/rld/rld: $(RLD_OBJS) $(BUILD_DIR)/std/std.ranlib $(ELF_RAN)
    @mkdir -p $(BUILD_DIR)/rld
    $(RLD) elf --script rld.rld $@ $^

$(BUILD_DIR)/rld/src/%.obj: src/%.rasm $(ELF_RAN_RASMH)
    @mkdir -p $(BUILD_DIR)/rld/src $(BUILD_DIR)/rld/src/elf $(BUILD_DIR)/rld/src/script $(BUILD_DIR)/rld/src/link $(BUILD_DIR)/rld/src/output
    $(RASM) --include-dir $(STD_INCLUDE_DIR) --include-dir $(ELF_INCLUDE_DIR) --include-dir $(ELF_RAN_INCLUDE_DIR) $< $@
