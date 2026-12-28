# elf-ran ELF64 格式库构建 Makefile（ranlang 源码经 ranc 生成 rasm 与供 rasm/rld 使用的 rasmh）

include ../Makefile.common

ELF_RAN_SRCS = src/lib.ran src/elf.ran src/elf/util.ran src/elf/ehdr.ran src/elf/records.ran src/elf/strtab.ran
ELF_RAN_RASM = $(BUILD_DIR)/elf-ran/src/elf_ran.rasm
ELF_RAN_OBJ = $(BUILD_DIR)/elf-ran/src/elf_ran.obj

.PHONY: all libelf_ran install clean

all: libelf_ran

libelf_ran: $(BUILD_DIR)/elf-ran/libelf_ran.ranlib

install: all
    cp $(BUILD_DIR)/elf-ran/libelf_ran.ranlib $(INSTALL_DIR)/libelf_ran.ranlib

clean:
    rm -rf $(BUILD_DIR)/elf-ran

$(BUILD_DIR)/elf-ran/libelf_ran.ranlib: $(ELF_RAN_OBJ)
    @mkdir -p $(BUILD_DIR)/elf-ran
    $(RLD) ranlib $@ $^

$(ELF_RAN_OBJ): $(ELF_RAN_RASMH)
    @mkdir -p $(BUILD_DIR)/elf-ran/src
    $(RASM) $(ELF_RAN_RASM) $@

$(ELF_RAN_RASMH): $(ELF_RAN_SRCS) $(RANC)
    @mkdir -p $(BUILD_DIR)/elf-ran/src $(ELF_RAN_INCLUDE_DIR)/elf
    $(RANC) --export-rasmh $@ -o $(ELF_RAN_RASM) src/lib.ran
