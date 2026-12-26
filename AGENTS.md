# ran-project 开发规则

- **硬约束：禁止依赖本项目之外的任何工具。** `rasm`、`texted` 及其源码、二进制的编写、修改、生成和验证只能依赖本项目自身的工具链与产物：不得使用外部汇编器、链接器、反汇编器、编译器、objcopy/objdump 或 Python/Node 等脚本/转换工具来编写、反汇编、生成、转写或自动修改实现与源码；只能运行本项目自身的程序进行验证和必要的逐字节比较；文本源码修改必须通过 `.install/texted` 手工完成，不得用外部工具自动生成、转写或反推源码。
- 每次修改 rasm、增加新的指令/语法支持并汇编出新的 `rasm` 后，必须立即用新支持把 `rasm/src/` 各模块中对应的原始字节或旧写法替换为汇编语句。
- 替换后必须用新 `rasm` 重新汇编 `rasm/src/` 各模块，确认输出逐字节一致并验证自举（新 `rasm` 汇编自身源码输出与自身逐字节一致）。
- 修改文本源码优先通过 `.install/texted` 完成；详细说明见 `README.md` 与 `.ai/rules.md`。
- 编译器不能因类型大小不确定或类型过大而生成隐式内存分配行为：生成代码不得隐式分配堆内存；按值复制只能使用寄存器或栈空间，堆内存分配必须是程序的显式行为。
- 基础工具链与标准库的所有中间产物与目标产物都按原程序目录结构放在根目录 `build/` 中；构建目标只写入 `build/`，由根目录 `Makefile` 的 `install` 目标将 `build/` 目标产物安装到 `.install/`，不得在构建目标中写入 `.install/`；`.install/rasm`、`.install/rld`、`.install/texted`、`.install/rmake`、`.install/ranc`、`.install/libran.ranlib`、`.install/std.ranlib`、`.install/std.core.ranlib` 是当前入口，`.install/rasm`、`.install/rld` 与 `.install/rmake` 纳入 git。标准库构建时由 `rld ranlib` 生成 `build/std/std.ranlib`，同时构建仅含 `std.core` 模块的 `build/std/std.core.ranlib`；其它程序链接标准库时使用 `.install/std.ranlib`，平台无关程序可链接 `.install/std.core.ranlib`。根目录 `Makefile` 由 rmake 执行，使用 `subproject <target_name>: <path>` 声明各程序子项目（`std`、`rasm`、`rld`、`texted`、`rmake`、`ranlang`、`metaverse`），并通过 `./.install/rmake <子项目> [目标...]` 将 `all`、`install`、`test`、`clean` 分发到各程序自己的 Makefile（`std/Makefile`、`rasm/Makefile`、`rld/Makefile`、`texted/Makefile`、`rmake/Makefile`、`ranlang/Makefile`、`ranlang/libran/Makefile`、`ranlang/ranc/Makefile`、`metaverse/Makefile`），配方行不强制制表符缩进；rmake 的构建与 Makefile 子集见 `rmake/README.md`；其中 `ranlang/Makefile` 通过 `include` 引入 `ranlang/libran/Makefile` 与 `ranlang/ranc/Makefile`。各 Makefile 通过 `include` 引入 `Makefile.common`，其中基于 rmake 内建变量 `$(RMAKE_PROJECT_DIR)` 定义 `BUILD_DIR`、`INSTALL_DIR`、`RASM`、`RLD`、`RMAKE`、`STD_INCLUDE_DIR` 等变量。
- 汇编语句的注释不要重复指令本身，只保留补充说明。
- 汇编源码统一使用 4 空格缩进：标签、注释和顶层 `alias` 顶格，作用域花括号顶格，指令、`.uXX` 数据行及作用域内的 `alias` 缩进 4 空格。
- 函数/顶层标签之间及段注释前后使用空行分隔，局部标签保持紧凑。
- 栈上变量在对应 `{ }` 作用域内用 `alias` 命名（如 `alias SAVE = rsp + 8`），使用处按全局变量风格通过 `[别名]` 或直接别名引用；作用域块写在函数标签内部，不包裹 `.export` 与函数符号；除序言/尾声保存 callee-saved 寄存器外，不保留未命名的 `[rsp + 偏移]` 或匿名临时 `push`/`pop` 栈槽。
- 直接被汇编的源码使用 `.rasm` 后缀；被 `.include` 引入的共享源码使用 `.rasmh` 后缀；源码中不内嵌 ELF 头模板，可执行文件由 `rld elf` 生成（原始镜像用 `rld raw`）。
- `std/src/core`（`std.core`）为平台无关库，`std` 下其余命名空间可依赖操作系统；`std` 源码位于 `std/src/`，对外 `.extern` 声明位于 `std/include/std/`，include 路径以 `std/` 开头；直接依赖操作系统的源码必须使用 `.linux.rasm` / `.linux.rasmh` 后缀，其它程序不能直接使用平台实现文件，必须通过跨平台实现文件间接调用和 include。
- `std.core` 只能包含代码，禁止定义会成为程序符号的变量或数据对象（全局/本地数据标签及 `.uXX`、`.str`、`.rstr`、`res(n)` 等数据定义）；汇编期常量使用 `alias`，运行期状态由调用方传入结构地址或由非 core 包装持有。
- 不依赖平台的功能必须在 `std.core` 中实现；非 core 命名空间仅可提供包装，危险操作不提供非 core 包装；传递内存区域一律使用 `ptr` 与 `len`，禁止使用首尾指针（start/end）。
- 禁止任何 C 式字符串（依赖终止符的字符串）：所有字符串都必须带显式长度（汇编期常量或运行时计算值），接口统一传递 `ptr` 与 `len`；不得提出或添加 C 字符串形式的标准库接口。
- 所有源码文件必须以换行符结尾。
- 符号的 `.export` 指令写在对应标签定义紧邻上方，保持可读性。
- 各子项目文档位于自身目录的 `README.md`；项目 `README.md` 只描述整体结构、开发流程与约定。
