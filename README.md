# ranlang

ranlang 是一个从零开始的自举式 x86-64 工具链项目：不依赖外部汇编器、链接器、编译器或脚本工具，
从手写 ELF64 二进制出发，逐步使用自身工具链构建汇编器、文本编辑器与操作系统内核。
项目源码、二进制与验证过程均只使用仓库自身产物完成。

## 目录结构

- `rasm/`：x86-64 汇编器 `rasm`，详见 [`rasm/README.md`](rasm/README.md)
- `texted/`：行列号文本编辑器 `texted`，详见 [`texted/README.md`](texted/README.md)
- `metaverse/`：操作系统内核 `metaverse`，详见 [`metaverse/README.md`](metaverse/README.md)
- `rld/`：目标文件链接器 `rld` 与 `ROBJ` 目标文件格式，详见 [`rld/README.md`](rld/README.md) 与
  [`rld/OBJECT_FORMAT.md`](rld/OBJECT_FORMAT.md)
- `std/`：标准库 `std`，详见 [`std/README.md`](std/README.md)
- `.ai/rules.md`、`AGENTS.md`：开发硬约束、工作流程与汇编代码风格

## 开发流程

主流程为：修改 `rasm/src/` 或 `rld/src/` 中对应模块（`.rasm` 为独立汇编模块，`.rasmh` 为被 `.include` 的共享定义）→
用当前 `rasm/rasm` 分别汇编各 `.rasm` 模块出 ROBJ 目标文件 → 用 `rld elf` 链接出新版程序 →
用新支持替换 `rasm/src/`、`rld/src/` 与 `texted/texted.rasm` 中的原始字节/旧写法 → 重新汇编并验证对象与链接产物逐字节一致。

自举与构建产物一致性验证：

```sh
for f in rasm preprocess front encode actions parser object directives instructions tables; do
    ./rasm/rasm --include-dir std/include "rasm/src/$f.rasm" "/tmp/$f.obj"
done
./rasm/rasm std/src/io/file.rasm /tmp/std_io_file.obj
./rasm/rasm std/src/core/allocate.rasm /tmp/std_core_allocate.obj
./rasm/rasm std/src/mem/allocate.rasm /tmp/std_mem_allocate.obj
./rasm/rasm std/src/io/file_buf.rasm /tmp/std_io_file_buf.obj
./rasm/rasm std/src/io/stdio.rasm /tmp/std_io_stdio.obj
./rasm/rasm std/src/core/mem.rasm /tmp/std_core_mem.obj
./rasm/rasm std/src/core/buf.rasm /tmp/std_core_buf.obj
./rasm/rasm std/src/buf.rasm /tmp/std_buf.obj
./rasm/rasm std/src/core/parse.rasm /tmp/std_core_parse.obj
./rasm/rasm std/src/parse.rasm /tmp/std_parse.obj
./rasm/rasm std/src/core/text.rasm /tmp/std_core_text.obj
./rasm/rasm std/src/text.rasm /tmp/std_text.obj
./rld/rld elf /tmp/rasm.new /tmp/rasm.obj /tmp/preprocess.obj /tmp/front.obj /tmp/encode.obj \
    /tmp/actions.obj /tmp/parser.obj /tmp/object.obj /tmp/directives.obj \
    /tmp/instructions.obj /tmp/tables.obj /tmp/std_io_file.obj && cmp /tmp/rasm.new rasm/rasm
./rasm/rasm --include-dir std/include texted/texted.rasm /tmp/texted.obj
./rld/rld elf /tmp/texted.new /tmp/texted.obj /tmp/std_io_file.obj /tmp/std_io_file_buf.obj /tmp/std_io_stdio.obj /tmp/std_core_allocate.obj /tmp/std_mem_allocate.obj /tmp/std_core_mem.obj /tmp/std_core_buf.obj /tmp/std_buf.obj /tmp/std_core_parse.obj /tmp/std_parse.obj /tmp/std_core_text.obj /tmp/std_text.obj && cmp /tmp/texted.new texted/texted
for f in rld io util object symbols reloc layout elf; do
    ./rasm/rasm --include-dir std/include "rld/src/$f.rasm" "/tmp/rld_$f.obj"
done
./rld/rld elf /tmp/rld.new /tmp/rld_rld.obj /tmp/rld_io.obj /tmp/rld_util.obj \
    /tmp/rld_object.obj /tmp/rld_symbols.obj /tmp/rld_reloc.obj /tmp/rld_layout.obj \
    /tmp/rld_elf.obj /tmp/std_io_file.obj && cmp /tmp/rld.new rld/rld
```

详细开发规则见 [`.ai/rules.md`](.ai/rules.md) 与 [`AGENTS.md`](AGENTS.md)。

## 开发约定

- 仅使用仓库自身工具链与产物：不使用外部汇编器、链接器、反汇编器、编译器、objcopy/objdump 或脚本工具生成/修改源码。
- 文本源码修改通过 `texted/texted` 手工完成；`rasm` 只负责汇编源文件，不改写源文件。
- 每次为 `rasm` 增加指令/语法支持并汇编出新版后，立即用新支持替换 `rasm/src/` 各模块与
  `texted/texted.rasm` 中对应的原始字节/旧写法，再重新汇编并验证逐字节一致与自举保持。
- 直接被汇编的源码使用 `.rasm` 后缀；被 `.include` 引入的共享源码使用 `.rasmh` 后缀。
- 源码中不内嵌 ELF 头模板；可执行文件由 `rld elf` 生成，原始镜像由 `rld raw` 生成。
- 标准库位于 `std/`：源码放在 `std/src/`，对外符号的 `.extern` 声明放在 `std/include/std/`（include 路径以 `std/` 开头，如 `.include "std/io/file.rasmh"`）；`std.core` 为平台无关库；直接依赖操作系统的源码使用 `.linux.rasm` / `.linux.rasmh` 后缀，其它程序不能直接使用平台实现文件，必须通过跨平台实现文件间接调用和 include。
- 不依赖平台的功能必须在 `std.core` 中实现；非 core 命名空间仅可提供包装，危险操作不提供非 core 包装。
- 传递内存区域一律使用 `ptr` 与 `len`，禁止使用首尾指针（start/end）。
- 头文件搜索可通过 `--include-dir <dir>` 多次指定；`.include` 相对路径找不到时按指定顺序搜索这些目录。
- 所有源码文件必须以换行符结尾。
- 符号的 `.export` 指令写在对应标签定义紧邻上方。
- 汇编源码统一 4 空格缩进：标签、注释与 `alias` 顶格，指令与 `.uXX` 数据行缩进 4 空格；
  函数/顶层标签之间及段注释前后空行分隔，局部标签保持紧凑；指令注释只补充说明，不重复指令本身。

## 下一步

- 继续扩展工具链并推进 `metaverse` 内核开发。
- 保持各子项目源码与可执行文件逐字节对应及自举不动点。
