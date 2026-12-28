# elf-ran

`elf-ran` 是 ran-project 的 ELF64 小端 x86-64 格式库，使用 ranlang 编写，封装 `rasm` 与 `rld` 共用的 ELF 文件头写入、节/程序头记录字段写入、符号表/重定位记录写入、字符串表追加以及基础对象头校验。库产物为 `build/elf-ran/libelf_ran.ranlib`，安装为 `.install/libelf_ran.ranlib`。

## 源码与构建

- `src/lib.ran`：根模块，声明 `pub mod elf;`。
- `src/elf.ran`：`elf` 模块声明 `ehdr`、`records`、`strtab` 与内部 `util` 模块。
- `src/elf/util.ran`：`u8/u16/u32/u64` 指针读写辅助（`pub(super)`，不链接导出）。
- `src/elf/ehdr.ran`：文件头写入与对象头校验。
- `src/elf/records.ran`：节头、程序头、符号表与重定位记录字段写入及重定位宽度查询。
- `src/elf/strtab.ran`：字符串表追加辅助。

构建时由 `ranc --export-rasmh` 从 ranlang 源码同时生成 `build/elf-ran/src/elf_ran.rasm` 与 `build/elf-ran/include/elf/elf.rasmh`，再由 `rasm` 汇编出对象文件、`rld ranlib` 合并为 `build/elf-ran/libelf_ran.ranlib`：

```sh
./.install/rmake ranlang
./.install/rmake elf-ran
./.install/rmake elf-ran install
```

`elf-ran` 依赖已构建的 `ranc`，而 `rasm`/`rld` 依赖生成的 rasmh，因此根 `Makefile` 按 `std`、`ranlang`、`elf-ran`、`rasm`、`rld` 的顺序构建；单独构建 `elf-ran` 前需已构建 `ranlang`。

其它 rasm 程序通过 `--include-dir build/elf-ran/include` 引入生成的 `elf/elf.rasmh`（声明 `elf.<模块>.<函数>` 的 `.extern` 符号），可再通过 `--include-dir elf-ran/include` 引入 `elf/defs.rasmh` 常量定义；链接 `build/elf-ran/libelf_ran.ranlib` 或 `.install/libelf_ran.ranlib`。

## 接口

- `elf.ehdr.write_rel(buf, shoff, shnum)`：写入 ELF64 `ET_REL` 文件头，`e_shstrndx = shnum - 1`。
- `elf.ehdr.write_exec(buf, entry, phoff, shoff, phnum, shnum)`：写入 ELF64 `ET_EXEC` 文件头，`e_shstrndx = shnum - 1`。
- `elf.ehdr.check_object(ptr, size)`：校验基础 ELF64 `ET_REL` x86-64 文件头，返回 1/0。
- `elf.records.shdr_head(shdr, name, type, flags, addr, offset)` / `elf.records.shdr_tail(shdr, size, link, info, addralign, entsize)`：写入 `Elf64_Shdr` 字段。
- `elf.records.write_shdr_section(shdr, name, type, offset, size, align)`：写入普通 `PROGBITS` 节头。
- `elf.records.write_shdr_rela(shdr, name, offset, count, symtab, target)`：写入 `.rela` 节头（`link = symtab`，`info = target`，大小 `count * 24`）。
- `elf.records.write_shdr_symtab(shdr, name, offset, count, strtab, first_global)`：写入 `.symtab` 节头（`link = strtab`，`info = first_global`，大小 `count * 24`）。
- `elf.records.write_shdr_strtab(shdr, name, offset, size)`：写入字符串表节头。
- `elf.records.phdr_load(phdr, flags, offset, vaddr, filesz, memsz)`：写入 `PT_LOAD` 程序头（`p_paddr = p_vaddr`，`p_align = 0x1000`）。
- `elf.records.write_sym(sym, name, info, shndx, value, size)`：写入 `Elf64_Sym`。
- `elf.records.write_sym_size(sym, size)`：改写已有符号项的 `st_size`。
- `elf.records.write_rela(rela, offset, sym_index, type, addend)`：写入 `Elf64_Rela`。
- `elf.records.reloc_width(type)`：按 `R_X86_64_*` 类型返回字段宽度，未支持类型返回 0。
- `elf.strtab.append_bytes(dst, src, len)`：复制 `len` 字节到字符串表目标位置，返回 `len`。
- `elf.strtab.append_name(dst, src, len)`：复制 `len` 字节并追加 NUL 结尾，返回写入长度 `len + 1`。

对外符号统一使用 `elf.<模块>.<函数>` 的 dot 分隔模块路径，由 `ranc --export-rasmh` 生成到 `build/elf-ran/include/elf/elf.rasmh`；`elf-ran/include/elf/defs.rasmh` 保留 ELF64 常量定义。
