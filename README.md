# ran-project

ran-project 是一个从零开始的自举式 x86-64 工具链项目：不依赖外部汇编器、链接器、编译器或脚本工具，
从手写 ELF64 二进制出发，逐步使用自身工具链构建汇编器、文本编辑器与操作系统内核。
项目源码、二进制与验证过程均只使用仓库自身产物完成。

## 目录结构

- `rasm/`：x86-64 汇编器 `rasm`，详见 [`rasm/README.md`](rasm/README.md)
- `texted/`：行列号文本编辑器 `texted`，详见 [`texted/README.md`](texted/README.md)
- `metaverse/`：操作系统内核 `metaverse`，详见 [`metaverse/README.md`](metaverse/README.md)
- `rld/`：目标文件链接器 `rld` 与 `ROBJ` 目标文件格式，详见 [`rld/README.md`](rld/README.md) 与
  [`rld/OBJECT_FORMAT.md`](rld/OBJECT_FORMAT.md)
- `std/`：标准库 `std`，详见 [`std/README.md`](std/README.md)
- `build/`：工具链构建的中间产物与目标产物
- `.install/`：从 `build/` 复制的当前工具链可执行文件
- `.ai/rules.md`、`AGENTS.md`：开发硬约束、工作流程与汇编代码风格

## 开发流程

主流程为：修改 `rasm/src/` 或 `rld/src/` 中对应模块（`.rasm` 为独立汇编模块，`.rasmh` 为被 `.include` 的共享定义）→
用当前 `.install/rasm` 分别汇编各 `.rasm` 模块出 ROBJ 目标文件到 `build/` 下对应的原程序目录结构 → 用 `.install/rld elf` 链接出新版程序到 `build/` 对应目录 →
用新支持替换 `rasm/src/`、`rld/src/` 与 `texted/texted.rasm` 中的原始字节/旧写法 → 重新汇编并验证对象与链接产物逐字节一致，
构建完成后将 `build/` 中对应程序目录下的目标产物复制到 `.install/`。

自举与构建产物一致性验证：

```sh
mkdir -p build/rasm/src build/rld/src build/texted build/std/src/core build/std/src/io build/std/src/mem
for f in rasm preprocess front encode actions parser object directives instructions tables; do
    ./.install/rasm --include-dir std/include "rasm/src/$f.rasm" "build/rasm/src/$f.obj"
done
./.install/rasm std/src/io/file.rasm build/std/src/io/file.obj
./.install/rasm std/src/core/allocate.rasm build/std/src/core/allocate.obj
./.install/rasm std/src/mem/allocate.rasm build/std/src/mem/allocate.obj
./.install/rasm std/src/io/file_buf.rasm build/std/src/io/file_buf.obj
./.install/rasm std/src/io/stdio.rasm build/std/src/io/stdio.obj
./.install/rasm std/src/core/mem.rasm build/std/src/core/mem.obj
./.install/rasm std/src/mem/copy.rasm build/std/src/mem/copy.obj
./.install/rasm std/src/mem/compare.rasm build/std/src/mem/compare.obj
./.install/rasm std/src/mem/fill.rasm build/std/src/mem/fill.obj
./.install/rasm std/src/core/buf.rasm build/std/src/core/buf.obj
./.install/rasm std/src/buf.rasm build/std/src/buf.obj
./.install/rasm std/src/core/parse.rasm build/std/src/core/parse.obj
./.install/rasm std/src/parse.rasm build/std/src/parse.obj
./.install/rasm std/src/core/text.rasm build/std/src/core/text.obj
./.install/rasm std/src/text.rasm build/std/src/text.obj
./.install/rasm std/src/core/unicode.rasm build/std/src/core/unicode.obj
./.install/rasm std/src/unicode.rasm build/std/src/unicode.obj
./.install/rasm std/src/process.rasm build/std/src/process.obj
./.install/rld ranlib build/std/std.ranlib \
    build/std/src/io/file.obj build/std/src/core/allocate.obj build/std/src/mem/allocate.obj \
    build/std/src/io/file_buf.obj build/std/src/io/stdio.obj build/std/src/core/mem.obj \
    build/std/src/mem/copy.obj build/std/src/mem/compare.obj build/std/src/mem/fill.obj \
    build/std/src/core/buf.obj build/std/src/buf.obj build/std/src/core/parse.obj \
    build/std/src/parse.obj build/std/src/core/text.obj build/std/src/text.obj \
    build/std/src/core/unicode.obj build/std/src/unicode.obj build/std/src/process.obj
if [ -f .install/std.ranlib ]; then cmp build/std/std.ranlib .install/std.ranlib; fi
cp build/std/std.ranlib .install/std.ranlib
./.install/rld elf build/rasm/rasm build/rasm/src/rasm.obj build/rasm/src/preprocess.obj build/rasm/src/front.obj build/rasm/src/encode.obj \
    build/rasm/src/actions.obj build/rasm/src/parser.obj build/rasm/src/object.obj build/rasm/src/directives.obj \
    build/rasm/src/instructions.obj build/rasm/src/tables.obj .install/std.ranlib
chmod +x build/rasm/rasm
cmp build/rasm/rasm .install/rasm
./.install/rasm --include-dir std/include texted/texted.rasm build/texted/texted.obj
./.install/rld elf build/texted/texted build/texted/texted.obj .install/std.ranlib
chmod +x build/texted/texted
if [ -f .install/texted ]; then cmp build/texted/texted .install/texted; fi
for f in rld io util object symbols reloc layout ranlib elf; do
    ./.install/rasm --include-dir std/include "rld/src/$f.rasm" "build/rld/src/$f.obj"
done
./.install/rld elf build/rld/rld build/rld/src/rld.obj build/rld/src/io.obj build/rld/src/util.obj \
    build/rld/src/object.obj build/rld/src/symbols.obj build/rld/src/reloc.obj build/rld/src/layout.obj \
    build/rld/src/ranlib.obj build/rld/src/elf.obj .install/std.ranlib
chmod +x build/rld/rld
cmp build/rld/rld .install/rld
cp build/rasm/rasm .install/rasm
cp build/rld/rld .install/rld
cp build/texted/texted .install/texted
```

详细开发规则见 [`.ai/rules.md`](.ai/rules.md) 与 [`AGENTS.md`](AGENTS.md)。

## 开发约定

- 仅使用仓库自身工具链与产物：不使用外部汇编器、链接器、反汇编器、编译器、objcopy/objdump 或脚本工具生成/修改源码。
- 文本源码修改通过 `.install/texted` 手工完成；`rasm` 只负责汇编源文件，不改写源文件。
- 每次为 `rasm` 增加指令/语法支持并汇编出新版后，立即用新支持替换 `rasm/src/` 各模块与
  `texted/texted.rasm` 中对应的原始字节/旧写法，再重新汇编并验证逐字节一致与自举保持。
- 直接被汇编的源码使用 `.rasm` 后缀；被 `.include` 引入的共享源码使用 `.rasmh` 后缀。
- 源码中不内嵌 ELF 头模板；可执行文件由 `rld elf` 生成，原始镜像由 `rld raw` 生成，多个对象可经 `rld ranlib` 合并为新的 `ROBJ`。
- 基础工具链的所有中间产物与目标产物均放在根目录 `build/` 中，并按原程序目录结构分目录存放；构建完成后从 `build/` 复制目标产物 `rasm`、`rld`、`texted` 与 `std.ranlib` 到 `.install/`，不得直接把构建输出写到 `.install/`；`.install/rasm` 与 `.install/rld` 纳入 git，`.install/texted` 与 `.install/std.ranlib` 由构建生成。
- 标准库位于 `std/`：源码放在 `std/src/`，对外符号的 `.extern` 声明放在 `std/include/std/`（include 路径以 `std/` 开头，如 `.include "std/io/file.rasmh"`）；构建标准库时由 `rld ranlib` 生成 `build/std/std.ranlib` 并复制为 `.install/std.ranlib`，其它程序链接标准库时直接使用 `std.ranlib`；`std.core` 为平台无关库；直接依赖操作系统的源码使用 `.linux.rasm` / `.linux.rasmh` 后缀，其它程序不能直接使用平台实现文件，必须通过跨平台实现文件间接调用和 include。
- 不依赖平台的功能必须在 `std.core` 中实现；非 core 命名空间仅可提供包装，危险操作不提供非 core 包装。
- 传递内存区域一律使用 `ptr` 与 `len`，禁止使用首尾指针（start/end）。
- 头文件搜索可通过 `--include-dir <dir>` 多次指定；`.include` 相对路径找不到时按指定顺序搜索这些目录。
- 所有源码文件必须以换行符结尾。
- 符号的 `.export` 指令写在对应标签定义紧邻上方。
- 汇编源码统一 4 空格缩进：标签、注释与顶层 `alias` 顶格，作用域花括号顶格，指令、`.uXX` 数据行及作用域内的 `alias` 缩进 4 空格；
  函数/顶层标签之间及段注释前后空行分隔，局部标签保持紧凑；指令注释只补充说明，不重复指令本身。
- 栈上变量在对应 `{ }` 作用域内用 `alias` 命名（如 `alias SAVE = rsp + 8`），使用处按全局变量风格通过 `[别名]` 或直接别名引用；作用域块写在函数标签内部，不包裹 `.export` 与函数符号；除序言/尾声保存 callee-saved 寄存器外，不保留未命名的 `[rsp + 偏移]` 或匿名临时 `push`/`pop` 栈槽。

## 下一步

- 继续扩展工具链并推进 `metaverse` 内核开发。
- 保持各子项目源码与可执行文件逐字节对应及自举不动点。
