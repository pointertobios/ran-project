# ran-project

ran-project 是一个从零开始的自举式 x86-64 工具链项目。它不依赖外部汇编器、链接器、编译器或脚本工具，
从手写 ELF64 二进制出发，逐步使用自身工具链构建汇编器、文本编辑器与操作系统内核。
项目源码、二进制与验证过程均只使用仓库自身产物完成。

## 项目导航

### 工具链

- [`rasm/`](rasm/README.md)：两趟式 x86-64 汇编器，输出 `ROBJ` 目标文件。
- [`rld/`](rld/README.md)：链接器，生成 ELF64、原始镜像或合并 `ROBJ` 库；格式见
  [`rld/OBJECT_FORMAT.md`](rld/OBJECT_FORMAT.md)。
- [`texted/`](texted/README.md)：使用 ranlang 编写的行列号文本编辑器，用于通过自身工具链维护源码。
- [`rmake/`](rmake/README.md)：轻量 Makefile 构建工具。
- [`ranlang/`](ranlang/libran/README.md)：ranlang 语言项目。
  - [`ranlang/libran/`](ranlang/libran/README.md)：编译器前端库。
  - [`ranlang/ranc/`](ranlang/ranc/README.md)：编译器入口。

### 运行环境与系统

- [`std/`](std/README.md)：平台无关核心库与 Linux 平台包装。
- [`metaverse/`](metaverse/README.md)：x86-64 操作系统内核。

### 构建系统

- [`Makefile`](Makefile)：根目录 rmake 构建分发入口，声明 `std`、`rasm`、`rld`、`texted`、`rmake`、
  `ranlang`、`metaverse` 子项目，并定义 `all`、`install`、`test`、`clean`。
- [`Makefile.common`](Makefile.common)：公共构建变量，基于 `RMAKE_PROJECT_DIR` 定义 `BUILD_DIR`、
  `INSTALL_DIR`、`RASM`、`RLD`、`RMAKE`、`STD_INCLUDE_DIR`。
- `build/`：所有中间产物与目标产物，按源码目录结构存放。
- `.install/`：从 `build/` 安装的当前工具链与库入口。

各程序与库维护自己的 Makefile；根 Makefile 通过 `subproject` 与 `./.install/rmake <子项目> [目标...]`
分发到子目录。`ranlang/Makefile` 再通过 `include` 引入 `ranlang/libran/Makefile` 与
`ranlang/ranc/Makefile`。

### 规则与文档

- [`.ai/rules.md`](.ai/rules.md)：开发硬约束、工作流程与汇编代码风格。
- [`AGENTS.md`](AGENTS.md)：面向协作者的仓库级工作说明。
- 各子项目 README：说明该子项目的用法、支持内容与构建方式。

## 核心约定

### 工具链边界

- 只使用仓库自身工具链与产物，不使用外部汇编器、链接器、反汇编器、编译器、`objcopy`/`objdump` 或脚本
  工具生成、修改源码。
- 文本源码修改通过 `.install/texted` 手工完成；`rasm` 只负责汇编，不改写源文件。
- 为 `rasm` 增加指令/语法支持并汇编出新版后，立即用新支持替换 `rasm/src/` 各模块中对应的原始字节/旧写法，再重新汇编并验证逐字节一致与自举保持。

### 源码与模块

- 直接被汇编的源码使用 `.rasm` 后缀；被 `.include` 引入的共享源码使用 `.rasmh` 后缀。
- 源码中不内嵌 ELF 头模板；可执行文件由 `rld elf` 生成，原始镜像由 `rld raw` 生成，多个对象可由
  `rld ranlib` 合并为新的 `ROBJ`。
- 标准库分为平台无关的 `std.core` 与可依赖操作系统的其余命名空间；平台实现文件使用
  `.linux.rasm` / `.linux.rasmh` 后缀，且只能被跨平台实现文件间接 include 和调用。
- 头文件搜索可通过 `--include-dir <dir>` 多次指定；`.include` 相对路径找不到时按指定顺序搜索。
- 编译器不能因类型大小不确定或类型过大而生成隐式内存分配：生成代码只能使用寄存器或栈空间完成按值传递与复制，堆内存分配必须是程序的显式行为。

### 构建与安装

- `build/` 按原程序目录结构保存全部中间产物与目标产物；构建目标不得写入 `.install/`。
- `install` 目标把 `rasm`、`rld`、`texted`、`rmake`、`ranc`、`libran.ranlib`、`std.ranlib` 与
  `std.core.ranlib`、`linux_startup.obj` 安装到 `.install/`。
- `.install/rasm`、`.install/rld` 与 `.install/rmake` 纳入 git；其它安装产物由 `install` 生成。
- rmake 的 Makefile 子集见 [`rmake/README.md`](rmake/README.md)。

### 汇编代码风格

- 统一 4 空格缩进；标签、注释与顶层 `alias` 顶格，作用域花括号顶格。
- 函数/顶层标签之间及段注释前后空行分隔，局部标签保持紧凑。
- 栈上变量在对应 `{ }` 作用域内用 `alias` 命名，并通过别名引用；除序言/尾声保存 callee-saved 寄存器
  外，不保留未命名的 `[rsp + 偏移]` 或匿名临时栈槽。
- 符号的 `.export` 写在对应标签定义紧邻上方。
- 指令注释只补充说明，不重复指令本身；所有源码文件必须以换行符结尾。

## 下一步

- 继续扩展工具链并推进 `metaverse` 内核开发。
- 保持各子项目源码与可执行文件逐字节对应及自举不动点。
