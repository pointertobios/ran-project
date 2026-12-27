# elf-ran

`elf-ran` 是 ran-project 的 ELF64 小端 x86-64 格式库，封装 `rasm` 与 `rld` 共用的 ELF 常量、文件头写入、节/程序头记录字段写入、符号表/重定位记录写入以及基础对象头校验。库产物为 `build/elf-ran/libelf_ran.ranlib`，安装为 `.install/libelf_ran.ranlib`。

## 使用

```sh
./.install/rmake elf-ran
./.install/rmake elf-ran install
```

其它程序通过 `--include-dir elf-ran/include` 引入 `elf/elf.rasmh`，并链接 `build/elf-ran/libelf_ran.ranlib` 或 `.install/libelf_ran.ranlib`。

## 接口

- `elf.ehdr.write_rel(buf, shoff, shnum)`：写入 ELF64 `ET_REL` 文件头，`e_shstrndx = shnum - 1`。
- `elf.ehdr.write_exec(buf, entry, phoff, shoff, phnum, shnum)`：写入 ELF64 `ET_EXEC` 文件头，`e_shstrndx = shnum - 1`。
- `elf.ehdr.check_object(ptr, size)`：校验基础 ELF64 `ET_REL` x86-64 文件头，返回 1/0。
- `elf.records.shdr_head(shdr, name, type, flags, addr, offset)` / `elf.records.shdr_tail(shdr, size, link, info, addralign, entsize)`：写入 `Elf64_Shdr` 字段。
- `elf.records.phdr_load(phdr, flags, offset, vaddr, filesz, memsz)`：写入 `PT_LOAD` 程序头（`p_paddr = p_vaddr`，`p_align = 0x1000`）。
- `elf.records.write_sym(sym, name, info, shndx, value, size)`：写入 `Elf64_Sym`。
- `elf.records.write_rela(rela, offset, sym_index, type, addend)`：写入 `Elf64_Rela`。
- `elf.records.reloc_width(type)`：按 `R_X86_64_*` 类型返回字段宽度，未支持类型返回 0。

对外符号统一使用 `elf.<模块>.<函数>` 的 dot 分隔模块路径；`elf-ran/include/elf/elf.rasmh` 是公共入口（引入常量并声明这些符号），`elf-ran/include/elf/defs.rasmh` 是常量定义。
