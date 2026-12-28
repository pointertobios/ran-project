# ran-project 长期规则

## 硬约束：禁止依赖项目外工具

本项目的工具链（手写二进制 → hex-writer → rasm → texted）必须只依赖本项目自身的工具链和产物完成编写、修改、生成与验证：

- 不得使用外部汇编器、链接器、反汇编器、编译器、objcopy/objdump 或 Python/Node 等脚本/转换工具来编写、反汇编、生成、转写或自动修改 `rasm` / `texted` 的实现、源码和二进制。
- 文本源码修改必须通过 `.install/texted` 手工完成，不得使用自动脚本批量生成、转写或反推源码。
- 不得用外部工具反汇编或导出项目产物来重写源码。
- 验证只能运行本项目自身产物（如 `rasm`、`texted`）并进行必要的逐字节比较；发现问题也必须通过手工编辑源码修复。

## 新增支持后同步替换源码

每次修改 `rasm/src/` 中模块增加新的指令/语法支持并汇编出新的 `rasm` 后，必须立即：

1. 用新支持把 `rasm/src/` 中对应模块的原始字节/旧写法替换为汇编语句；
2. 用新 `rasm` 重新汇编 `rasm/src/` 各模块，确认输出均与替换前逐字节一致；
3. 验证新 `rasm` 汇编自身源码输出与自身逐字节一致（自举保持）。

文本源码修改优先通过 `.install/texted` 完成。项目 `README.md` 用于快速理解项目结构、开发流程与约定。

## 构建产物布局

- 基础工具链与库（`rasm`、`rld`、`texted`、`rmake`、`ranc`、`libran`、`libelf_ran`）以及标准库的所有中间产物与目标产物都必须放在仓库根目录 `build/` 中，并按原程序目录结构分目录存放；构建目标只写入 `build/`，不得写入 `.install/`。
- 构建标准库时，各 `std/src` 模块由 `rasm` 汇编后经 `rld ranlib` 合并为 `build/std/std.ranlib`，另构建仅含 `std.core` 模块的 `build/std/std.core.ranlib`。
- 构建 `elf-ran` 库时，`elf-ran/src` 的 ranlang 源码由 `ranc --export-rasmh` 同时生成 `build/elf-ran/src/elf_ran.rasm` 与 `build/elf-ran/include/elf/elf.rasmh`，再由 `rasm` 汇编后经 `rld ranlib` 合并为 `build/elf-ran/libelf_ran.ranlib`。
- 安装由根目录 `Makefile` 的 `install` 目标完成，将 `build/` 目标产物 `rasm`、`rld`、`texted`、`rmake`、`ranc`、`linux_startup.obj`、`ranlang.rld`、`libran.ranlib`、`std.ranlib`、`std.core.ranlib` 与 `libelf_ran.ranlib` 复制到 `.install/`；构建目标不得直接写入 `.install/`。
- `.install/rasm`、`.install/rld`、`.install/texted` 是当前工具链与文本编辑器的使用入口，`.install/rmake` 是 makefile 构建工具入口，`.install/ranc` 是 ranc 编译器入口，`.install/linux_startup.obj` 是 ranc Linux ELF 启动对象链接入口，`.install/ranlang.rld` 是 ranlang 程序默认链接脚本入口，`.install/libran.ranlib` 是编译器前端库链接入口，`.install/std.ranlib` 与 `.install/std.core.ranlib` 是标准库链接入口，`.install/libelf_ran.ranlib` 是 ELF 格式库链接入口；`rasm/`、`rld/`、`texted/` 源目录不再放置可执行文件。
- 其它程序链接完整标准库时直接使用 `.install/std.ranlib`，仅需平台无关 `std.core` 的程序链接 `.install/std.core.ranlib`，不再逐个列出 std 对象文件。
- `.install/rasm`、`.install/rld` 与 `.install/rmake` 纳入 git；`.install/texted`、`.install/ranc`、`.install/linux_startup.obj`、`.install/libran.ranlib`、`.install/std.ranlib`、`.install/std.core.ranlib`、`.install/ranlang.rld` 与 `.install/libelf_ran.ranlib` 由 `install` 目标安装生成。
- 根目录 `Makefile` 由 rmake 执行，使用 `subproject <target_name>: <path>` 声明各程序子项目，并通过 `./.install/rmake <子项目> [目标...]` 分发到各程序自己的 Makefile（`std/Makefile`、`elf-ran/Makefile`、`rasm/Makefile`、`rld/Makefile`、`texted/Makefile`、`rmake/Makefile`、`ranlang/Makefile`、`metaverse/Makefile`），其中 `ranlang/Makefile` 通过 `include` 引入 `ranlang/libran/Makefile` 与 `ranlang/ranc/Makefile`：各程序构建过程放在自身 Makefile 中，`all` 与各具体目标只在 `build/` 中构建，`install` 目标安装到 `.install/`；各 Makefile 通过 `include` 引入 `Makefile.common`，其中基于 rmake 内建变量 `$(RMAKE_PROJECT_DIR)` 定义 `BUILD_DIR`、`INSTALL_DIR`、`RASM`、`RLD`、`RMAKE`、`RANC`、`STD_INCLUDE_DIR`、`ELF_INCLUDE_DIR`、`ELF_RAN_INCLUDE_DIR`、`ELF_RAN_RASMH`、`ELF_RAN` 等变量；根 `Makefile` 的构建顺序为 `std`、`ranlang`、`elf-ran`、`rasm`、`rld`、`rmake`、`texted`；rmake 的 Makefile 子集与构建方式见 `rmake/README.md`，配方行可用空格或制表符缩进，不强制制表符。

## 源码与模块约定

- 直接被汇编的源码使用 `.rasm` 后缀；被 `.include` 引入的共享源码使用 `.rasmh` 后缀。
- 多个 `.rasm` 模块可分别汇编为 ELF64 `ET_REL` 对象后由 `rld elf --script <file>` 链接为可执行文件（原始镜像
  使用 `rld raw --script <file>`，合并对象使用 `rld ranlib`）；共享内存布局、结构与常量放入 `.rasmh` 供各模块 `.include`。
- 源码必须用 `.section <name>` 显式选择命名段，没有默认段；`.address` 与 `.reserve` 已从 `rasm` 移除。项目
  程序按 `code`（可执行代码）、`data`（可读写数据）、`rodata`（只读数据）、`reserve`（预留空间）约定命名段，
  段属性（`load`/`noload`、`perm`、`type`、`align`、`vaddr`）全部由链接脚本显式指定。
- 源码中不内嵌 ELF 头模板；可执行文件的 ELF 头由 `rld elf` 生成。链接 `elf`/`raw` 必须显式提供链接脚本，
  没有默认链接脚本、默认段属性、默认地址、默认入口或默认 GC 根；入口只由脚本 `entry` 指定，`rld` 不接受
  `--entry`。ranlang 程序（`ranc` 生成程序、`texted`、ranlang 测试）统一使用 ranlang 提供的默认链接脚本 `ranlang/ranlang.rld`（安装为 `.install/ranlang.rld`）；该默认只在 ranlang 语言层，`rld` 本身仍要求显式 `--script`。
- `std/src/core`（`std.core`）实现不依赖任何平台和操作系统的库；`std` 下的其余命名空间可以依赖操作系统。
- `std.core` 只能包含代码，禁止定义会成为程序符号的变量或数据对象（全局/本地数据标签及 `.uXX`、`.str`、`.rstr`、`res(n)` 等数据定义）；汇编期常量使用 `alias`，运行期状态由调用方传入结构地址或由非 core 包装持有。
- 直接依赖指定操作系统的源码必须使用 `.linux.rasm` / `.linux.rasmh` 这类文件后缀；其它程序不能直接使用平台实现文件，必须通过跨平台实现文件间接调用和 include。
- `std` 的源码放在 `std/src/`，对外符号的 `.extern` 声明放在 `std/include/std/`；外部程序可通过 `--include-dir` 指定目录并按 `std/...` 路径 include 头文件。
- `elf-ran` 的源码使用 ranlang 放在 `elf-ran/src/`（根模块 `src/lib.ran`），提供 `rasm`/`rld` 共用的 ELF64 格式代码（头/节/程序头/符号/重定位记录写入、字符串表追加与对象头校验）；对外符号必须使用 dot 分隔的模块路径（如 `elf.ehdr.write_rel`、`elf.records.write_sym`），由 `ranc --export-rasmh` 生成 `build/elf-ran/include/elf/elf.rasmh` 供 rasm 程序 include，并通过构建产物 `build/elf-ran/libelf_ran.ranlib` 或 `.install/libelf_ran.ranlib` 链接；`elf-ran/include/elf/defs.rasmh` 保留 ELF64 常量定义。
- `texted` 与 `rmake` 的源码按功能拆分为多个 ranlang 文件模块；运行时状态使用类型别名元组（暂代结构体）表示并通过 `&mut` 参数传递，禁止在模块级堆叠全局可变变量；记录列表通过 `std.buf` 存储并由类型化访问函数读写。
- `rmake` 的源码根模块为 `rmake/rmake.ran`（导入 `std.ran`、`ranlang.ran`、`types.ran`、`base.ran`、`buffers.ran`、`state.ran`、`records.ran`、`variables.ran`、`context.ran`、`rules.ran`、`parse.ran`、`build.ran`），由 `ranc` 生成 `build/rmake/rmake.rasm`、`rasm` 汇编为对象后使用 ranlang 默认链接脚本、`linux_startup.obj` 与 `std.ranlib` 链接为 `build/rmake/rmake`，安装为 `.install/rmake`；执行配方时通过启动对象导出的 `ranlang.environ()` 取得环境变量。
- 不依赖平台的功能必须在 `std.core` 中实现；非 core 命名空间仅可提供包装，危险操作不提供非 core 包装；传递内存区域一律使用 `ptr` 与 `len`，禁止使用首尾指针（start/end）。
- 禁止任何 C 式字符串（依赖终止符的字符串）：所有字符串都必须带显式长度（汇编期常量或运行时计算值），接口统一传递 `ptr` 与 `len`；不得提出或添加 C 字符串形式的标准库接口。
- 所有源码文件必须以换行符结尾。
- 符号的 `.export` 指令写在对应标签定义紧邻上方，保持可读性。
- ranlang 源码中，作为语句使用的 `if` 表达式结尾不写分号（语法允许省略），推荐统一省略。
- ranlang 函数结尾的返回值直接写表达式，不使用 `return`（仅用于提前返回）；无返回值函数结尾省略 `return;`。
- ranlang 整数字面量仅在无法由期望类型推断或需要特定类型时加后缀；函数返回值、显式 let 标注、函数实参、赋值右侧与运算符另一侧等可推断处不写类型后缀。
- 编译器不能因类型大小不确定或类型过大而生成隐式内存分配行为：生成代码不得隐式分配堆内存；大小未定类型的按值复制只能使用寄存器或栈空间，堆内存分配必须是程序的显式行为。
- ranlang 中面向字符串的包装函数接收 `&str` 或 `&mut str` 参数，在函数内部再转换为 `(usize, *u8)` 或调用底层 `ptr`/`len` 接口。
- ranlang 的 `let` 声明不写不必要的类型标注，仅在右侧表达式类型不易直接看出时标注；可变建议 `: mut` 与引用建议 `: &` 按需保留。
- ranlang 生成可执行文件时显式使用 `.section code`/`.section init_table`；全局初始化函数位于 `code` 段，签名为
  `fn();`，`init_table` 输入段按确定顺序放 8 字节地址条目且不写结束 0；最终可执行文件链接脚本用
  `input init_table` 与 `trailer 8 0` 生成唯一结束项，并用 `start_symbol`/`end_symbol` 定义
  `__init_table_start`/`__init_table_end` 供 `linux_startup` 在进入 `main` 前遍历调用。

## 注释风格

- 汇编语句的注释不要重复指令本身，只保留补充说明。
- 汇编源码统一使用 4 空格缩进：标签、注释和顶层 `alias` 顶格，作用域花括号顶格，指令、`.uXX` 数据行及作用域内的 `alias` 缩进 4 空格。
- 函数/顶层标签之间及段注释前后使用空行分隔，局部标签保持紧凑。
- 栈上变量在对应 `{ }` 作用域内用 `alias` 命名（如 `alias SAVE = rsp + 8`），使用处按全局变量风格通过 `[别名]` 或直接别名引用；作用域块写在函数标签内部，不包裹 `.export` 与函数符号；除序言/尾声保存 callee-saved 寄存器外，不保留未命名的 `[rsp + 偏移]` 或匿名临时 `push`/`pop` 栈槽。

## 文档组织

- 项目根目录 `README.md` 只描述项目整体结构、开发流程与约定，不展开子项目内容。
- 各子项目在自身目录维护 README：`rasm/README.md`、`texted/README.md`、`metaverse/README.md`、`rld/README.md`、`elf-ran/README.md`、`std/README.md`、`rmake/README.md`、`ranlang/libran/README.md`、`ranlang/ranc/README.md`，分别说明该子项目的用法、支持内容与构建方式。
