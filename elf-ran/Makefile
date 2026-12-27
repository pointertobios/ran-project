# elf-ran ELF64 格式库构建 Makefile

include ../Makefile.common

ELF_RAN_OBJS = $(BUILD_DIR)/elf-ran/src/ehdr.obj $(BUILD_DIR)/elf-ran/src/records.obj

.PHONY: all libelf_ran install clean

all: libelf_ran

libelf_ran: $(BUILD_DIR)/elf-ran/libelf_ran.ranlib

install: libelf_ran
    cp $(BUILD_DIR)/elf-ran/libelf_ran.ranlib $(INSTALL_DIR)/libelf_ran.ranlib

clean:
    rm -rf $(BUILD_DIR)/elf-ran

$(BUILD_DIR)/elf-ran/libelf_ran.ranlib: $(ELF_RAN_OBJS)
    @mkdir -p $(BUILD_DIR)/elf-ran
    $(RLD) ranlib $@ $^

$(BUILD_DIR)/elf-ran/src/%.obj: src/%.rasm
    @mkdir -p $(BUILD_DIR)/elf-ran/src
    $(RASM) --include-dir $(ELF_INCLUDE_DIR) $< $@
