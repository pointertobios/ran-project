# metaverse 内核镜像与 qemu 验证环境 Makefile

include ../Makefile.common
include ../std/Makefile

GRUB_MODULES = part_gpt fat ext2 normal configfile search search_fs_file search_label fshelp multiboot2 all_video efi_gop
OVMF_CODE = /usr/share/edk2/x64/OVMF_CODE.4m.fd
OVMF_VARS_SRC = /usr/share/edk2/x64/OVMF_VARS.4m.fd

.PHONY: metaverse check-env init-check install run clean

metaverse: build/entry.mb2

check-env:
    @for t in grub-mkimage parted mkfs.vfat mmd mcopy truncate qemu-system-x86_64; do command -v $$t >/dev/null 2>&1 || { echo "metaverse check-env: missing tool: $$t" >&2; exit 1; }; done
    @test -f $(OVMF_CODE) || { echo "metaverse check-env: missing edk2 file: $(OVMF_CODE)" >&2; exit 1; }
    @test -f $(OVMF_VARS_SRC) || { echo "metaverse check-env: missing edk2 file: $(OVMF_VARS_SRC)" >&2; exit 1; }
    @test -d /usr/lib/grub/x86_64-efi || { echo "metaverse check-env: missing grub modules: /usr/lib/grub/x86_64-efi" >&2; exit 1; }

init-check: check-env build/grub.cfg build/OVMF_VARS.4m.fd build/disk.img
    @echo metaverse check environment ready

install: metaverse init-check
    mcopy -o -i build/disk.img@@1048576 build/entry.mb2 ::/boot/entry.mb2

run: install
    qemu-system-x86_64 -name metaverse -machine q35 -cpu host -accel kvm -m 1G -smp 1 -net none -drive if=pflash,format=raw,readonly=on,file=$(OVMF_CODE) -drive if=pflash,format=raw,file=build/OVMF_VARS.4m.fd -drive file=build/disk.img,format=raw,if=virtio -s

clean:
    rm -f build/entry.obj build/main.obj build/entry.mb2

build/entry.obj: src/entry.rasm src/defs.rasmh
    @mkdir -p build
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $< $@

build/main.obj: src/main.rasm src/defs.rasmh
    @mkdir -p build
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $< $@

build/entry.mb2: build/entry.obj build/main.obj std-core
    $(RLD) raw $@ build/entry.obj build/main.obj $(BUILD_DIR)/std/std.core.ranlib

build/grub.cfg: Makefile
    @mkdir -p build
    printf 'set timeout=0\nset default=0\n\ninsmod part_gpt\ninsmod fat\ninsmod all_video\ninsmod multiboot2\n\nmenuentry "metaverse" {\n    multiboot2 /boot/entry.mb2\n}\n' > $@

build/OVMF_VARS.4m.fd: $(OVMF_VARS_SRC)
    @mkdir -p build
    cp $< $@

build/disk.img: build/grub.cfg Makefile
    rm -rf build/esp
    @mkdir -p build/esp/EFI/BOOT
    truncate -s 128M $@
    parted -s $@ mklabel gpt
    parted -s $@ mkpart ESP fat32 1MiB 127MiB
    parted -s $@ set 1 esp on
    mkfs.vfat -F 32 -n METAVERSE --offset=2048 $@ 129024
    grub-mkimage -O x86_64-efi -o build/esp/EFI/BOOT/BOOTX64.EFI -p /boot/grub $(GRUB_MODULES)
    mmd -i build/disk.img@@1048576 ::/EFI
    mmd -i build/disk.img@@1048576 ::/EFI/BOOT
    mmd -i build/disk.img@@1048576 ::/boot
    mmd -i build/disk.img@@1048576 ::/boot/grub
    mcopy -i build/disk.img@@1048576 build/esp/EFI/BOOT/BOOTX64.EFI ::/EFI/BOOT/BOOTX64.EFI
    mcopy -i build/disk.img@@1048576 $< ::/boot/grub/grub.cfg
    mcopy -i build/disk.img@@1048576 -s /usr/lib/grub/x86_64-efi ::/boot/grub/
    rm -rf build/esp
