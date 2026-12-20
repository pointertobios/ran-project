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
- `rmake/`：makefile 构建工具 `rmake`，详见 [`rmake/README.md`](rmake/README.md)
- `Makefile`：根目录 rmake 构建分发 Makefile（用 `subproject` 声明 `std`、`rasm`、`rld`、`texted`、`rmake`、`metaverse` 子项目，并定义 `all`、`install`、`test`、`clean` 目标）
- `Makefile.common`：根目录公共 Makefile 变量（基于 rmake 内建变量 `RMAKE_PROJECT_DIR` 定义 `BUILD_DIR`、`INSTALL_DIR` 等），由根目录与各程序 Makefile 通过 `include` 引入
- `std/Makefile`、`rasm/Makefile`、`rld/Makefile`、`texted/Makefile`、`rmake/Makefile`、`metaverse/Makefile`：各程序自身的构建与安装规则，根 Makefile 通过 `subproject` 与 `./.install/rmake <子项目> [目标...]` 分发到子目录执行
- `build/`：工具链构建的中间产物与目标产物
- `.install/`：从 `build/` 复制的当前工具链可执行文件
- `.ai/rules.md`、`AGENTS.md`：开发硬约束、工作流程与汇编代码风格

详细开发规则见 [`.ai/rules.md`](.ai/rules.md) 与 [`AGENTS.md`](AGENTS.md)。

## 开发约定

- 仅使用仓库自身工具链与产物：不使用外部汇编器、链接器、反汇编器、编译器、objcopy/objdump 或脚本工具生成/修改源码。
- 文本源码修改通过 `.install/texted` 手工完成；`rasm` 只负责汇编源文件，不改写源文件。
- 每次为 `rasm` 增加指令/语法支持并汇编出新版后，立即用新支持替换 `rasm/src/` 各模块与
  `texted/texted.rasm` 中对应的原始字节/旧写法，再重新汇编并验证逐字节一致与自举保持。
- 直接被汇编的源码使用 `.rasm` 后缀；被 `.include` 引入的共享源码使用 `.rasmh` 后缀。
- 源码中不内嵌 ELF 头模板；可执行文件由 `rld elf` 生成，原始镜像由 `rld raw` 生成，多个对象可经 `rld ranlib` 合并为新的 `ROBJ`。
- 基础工具链的所有中间产物与目标产物均放在根目录 `build/` 中，并按原程序目录结构分目录存放；构建目标只写入 `build/`，由根目录 `Makefile` 的 `install` 目标将 `build/` 中目标产物 `rasm`、`rld`、`texted`、`rmake`、`std.ranlib` 与 `std.core.ranlib` 安装到 `.install/`，不得在构建目标中直接写入 `.install/`；`.install/rasm`、`.install/rld` 与 `.install/rmake` 纳入 git，`.install/texted`、`.install/std.ranlib` 与 `.install/std.core.ranlib` 由 `install` 目标安装生成。
- 标准库位于 `std/`：源码放在 `std/src/`，对外符号的 `.extern` 声明放在 `std/include/std/`（include 路径以 `std/` 开头，如 `.include "std/io/file.rasmh"`）；标准库构建由 `rld ranlib` 生成 `build/std/std.ranlib` 与仅含 `std.core` 模块的 `build/std/std.core.ranlib`，`install` 目标安装为 `.install/std.ranlib` 与 `.install/std.core.ranlib`；其它程序链接完整标准库时使用 `std.ranlib`，平台无关程序可链接 `std.core.ranlib`；`std.core` 为平台无关库；直接依赖操作系统的源码使用 `.linux.rasm` / `.linux.rasmh` 后缀，其它程序不能直接使用平台实现文件，必须通过跨平台实现文件间接调用和 include。
- 根目录 `Makefile` 由 rmake 执行，使用 `subproject <target_name>: <path>` 声明各程序子项目，并通过 `./.install/rmake <子项目> [目标...]` 将 `all`、`install`、`test`、`clean` 分发到 `std/Makefile`、`rasm/Makefile`、`rld/Makefile`、`texted/Makefile`、`rmake/Makefile`、`metaverse/Makefile`；根目录与各程序 Makefile 通过 `include` 引入 `Makefile.common`，其中基于 rmake 内建变量 `$(RMAKE_PROJECT_DIR)` 定义 `BUILD_DIR`、`INSTALL_DIR`、`RASM`、`RLD`、`RMAKE`、`STD_INCLUDE_DIR` 等变量；配方行不强制制表符缩进（空格或制表符均可），rmake 的 Makefile 子集见 [`rmake/README.md`](rmake/README.md)。
- 不依赖平台的功能必须在 `std.core` 中实现；非 core 命名空间仅可提供包装，危险操作不提供非 core 包装；`std.core` 只能包含代码，禁止定义程序符号形式的变量或数据对象（运行期状态由调用方传入或由非 core 包装持有，汇编期常量使用 `alias`）。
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
