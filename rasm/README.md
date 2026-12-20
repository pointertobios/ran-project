# rasm

`rasm` 是 ran-project 项目中的两趟式 x86-64 汇编器，无 libc，输出 ROBJ v4 可重定位目标文件，
供 `rld` 链接为 ELF64 可执行文件或原始二进制镜像。目标文件格式见 [`../rld/OBJECT_FORMAT.md`](../rld/OBJECT_FORMAT.md)。
项目整体结构见 [`../README.md`](../README.md)，开发约束见 [`../.ai/rules.md`](../.ai/rules.md) 与 [`../AGENTS.md`](../AGENTS.md)。

## 使用

源码位于 `src/`，按模块拆分；直接被汇编的模块使用 `.rasm` 后缀，被 `.include` 的共享定义使用 `.rasmh` 后缀：

- `rasm.rasm`：程序入口、错误处理与基于 `std.io.file` 的文件/进程 I/O 封装
- `preprocess.rasm`：`.include`、`alias` 与词法作用域预处理
- `front.rasm`：词法 DFA、token 流、符号表、修复与表达式解析
- `encode.rasm`：字节输出、内存操作数与指令编码器
- `actions.rasm`：操作数解析辅助与分支/调用/数据指令编码入口
- `parser.rasm`：语句/行解析与第一趟主循环
- `object.rasm`：ROBJ 目标文件生成与符号化表达式一次多项式解析
- `directives.rasm`：汇编器指令解析
- `instructions.rasm`：指令编码
- `tables.rasm`：词法/语法/编码数据表
- `defs.rasmh`：被各模块 `.include` 的共享动态缓冲区描述符、结构与常量定义

内存管理：输入源、include 文件、预处理输出、镜像输出、符号/修复/导出表与 token 缓冲都通过 `std.mem.allocate` 按需增长，缓冲区描述符采用 `{end, cap, base}` 布局，不再受固定地址缓冲区大小限制。

标准库先按 [`../std/README.md`](../std/README.md) 构建并安装为 `.install/std.ranlib`。自举构建使用当前 `.install/rasm` 分别输出各模块的 ROBJ 目标文件到 `build/rasm/src/`，再由 `.install/rld elf` 直接链接 `.install/std.ranlib` 生成可执行文件 `build/rasm/rasm`，与 `.install/rasm` 比较后复制安装：

```sh
mkdir -p build/rasm/src
for f in rasm preprocess front encode actions parser object directives instructions tables; do
    ./.install/rasm --include-dir std/include "rasm/src/$f.rasm" "build/rasm/src/$f.obj"
done
./.install/rld elf build/rasm/rasm build/rasm/src/rasm.obj build/rasm/src/preprocess.obj build/rasm/src/front.obj build/rasm/src/encode.obj \
    build/rasm/src/actions.obj build/rasm/src/parser.obj build/rasm/src/object.obj build/rasm/src/directives.obj \
    build/rasm/src/instructions.obj build/rasm/src/tables.obj .install/std.ranlib
chmod +x build/rasm/rasm
cmp build/rasm/rasm .install/rasm
cp build/rasm/rasm .install/rasm
```

汇编器用法：

```sh
./.install/rasm [--include-dir <dir>]... <in.rasm> <out.obj>
```

命令行中的 `--include-dir <dir>` 可多次指定。
`.include` 相对路径先按当前源码文件所在目录查找，找不到时按 `--include-dir` 的指定顺序搜索外部 include 目录。
语法或 IO 错误输出 `rasm: error` 并退出 1。

## 目标文件输出

- 输出内容为 ROBJ v4 目标文件：文件头、连续镜像、导出表、变长重定位表、字符串表与地址映射分段表。
- 仅 `.export` 或 `.reserve` 符号、被重定位引用的符号以及镜像偏移 0 处的符号进入导出表；其余无重定位引用且未
  `.export`/`.reserve` 的局部标签不写入导出表，其字节并入前一个导出符号的 `size` 区间（或成为未覆盖字节）。
  `value` 为镜像内相对偏移，符号最终地址由地址映射分段表映射得到，`size` 为到下一个导出符号或镜像末尾的长度；默认 `flags = 0`，通过 `.export` 标记为 `GLOBAL`，通过 `.reserve` 标记为 `PRESERVE`。
- `.extern` 不进入导出表，只用于汇编期声明与校验；链接阶段仍由 `rld` 按重定位目标符号名解析其他对象的 `GLOBAL` 导出符号。
- 含符号修复表达式化为一次多项式 `A + Σ cᵢ·Sᵢ`：支持 `+`、`-`、一元 `-`、括号、符号与常量标量乘法（除法仅允许常量之间），再按修复类型生成 `R_ABS*`、`R_S32`、`R_PC8`、`R_PC16` 或 `R_PC32` 重定位；符号相乘或含符号除法等非线性形式报错。
- 相对重定位的 `addend` 已包含字段宽度及后续立即数字节长度（如 `call rel32` 为 `-4`）。
- `.address` 产生的地址跳跃记录到地址映射分段表；导出符号表与重定位表仍保存镜像偏移，链接器按分段表映射出符号与重定位字段地址。
- 顺序落入与运行时计算地址的保留限制见 [`../rld/OBJECT_FORMAT.md`](../rld/OBJECT_FORMAT.md)。

## 两趟流程

1. 第一趟：include 与 alias 预处理 → 词法分析 → token 递归下降解析；定义符号并输出镜像字节，含符号表达式先输出占位值并记录修复表。
2. 第二趟：生成导出表、重定位表、字符串表、地址映射分段表和文件头，并校验导出符号、重定位范围与表达式是否可化为一次多项式。

## 支持内容

- 数据定义：`.u8` / `.u16` / `.u32` / `.u64` 原始数据；值按位宽小端输出；每项也可写成 `res(n)`，按当前位宽预留 `n` 个零，`n` 为常量表达式且不能为负
- 地址设置：`.address [+]<表达式>` 设置符号地址计数器并记录地址映射分段；无 `+` 设置绝对地址，有 `+` 相对当前地址增加指定数值，表达式求出负数时报错；符号地址允许跳跃，仅 ELF 链接要求地址映射无跳跃
- 对齐：`.align <表达式>` 用零字节填充当前符号地址到最近的 `<表达式>` 倍数对齐边界，对齐值必须为正
- 字符串：
  - `.str "..."`：转义字符串，支持 C/C++ 转义字符（简单转义、1–3 位八进制、`\x` 十六进制、`\uXXXX` / `\UXXXXXXXX` UTF-8）；输出原始字节，不附加终止符，使用处显式给出长度
  - `.rstr #*"..."#*`：原始字符串，两侧 `#` 数量相同（可为 0），内容原样输出且可跨行；所有字符串数据均不附加终止符，使用处显式给出长度
- 符号与别名：`label:` 程序符号；`.export 符号[,符号...]` 将符号标记为 `GLOBAL`（可在定义前后出现）；`.extern 符号[,符号...]` 声明定义在其他 ROBJ 中的外部符号（不进入导出表；本地定义不得与其同名；重定位符号必须已定义或已声明）；`.reserve 符号[,符号...]` 将符号标记为 `PRESERVE`（可在定义前后出现，符号必须已定义，强制写入导出表并作为链接期 GC 根，未 `.export` 时仍为本地符号）；`alias 名称 = 值` 编译期纯文本替换
  - 别名作用域：用 `{` / `}` 划定词法作用域，`alias` 仅在所在作用域及其嵌套作用域内生效；同作用域内后定义的同名 alias 遮蔽先定义，嵌套作用域内的 alias 遮蔽外层；花括号在预处理阶段被移除，字符串、注释与原始字符串中的花括号不参与作用域
  - 栈上变量约定：在对应 `{ }` 作用域内用 `alias` 命名栈槽（如 `alias SAVE = rsp + 8`），使用处按全局变量风格通过 `[别名]` 或直接别名引用；作用域块写在函数标签内部，不包裹 `.export` 与函数符号；除序言/尾声保存 callee-saved 寄存器外，不保留未命名的 `[rsp + 偏移]` 或匿名临时 `push`/`pop` 栈槽
  - 符号名可包含 `.`（不能以 `.` 开头，行首 `.` 保留给汇编器指令），可利用 `模块.符号` 的形式实现命名空间
  - `.extern` 符号只能出现在会生成重定位的表达式（指令立即数、分支/RIP 相对、数据值等）中；未在本文件定义的 `.extern` 符号不能参与常量求值（`.address`、`.align`、`res(n)` 及寻址比例等），否则报错
- 包含：`.include "<path>"` 在预处理阶段读取目标文件（相对路径先按当前正在汇编的源码文件所在目录解析，支持嵌套；以 `/` 开头按绝对路径；相对路径找不到时按 `--include-dir` 指定目录顺序搜索），并将内容插入指令位置；被包含文件中的 `alias` 也会生效并受当前作用域约束；被包含的共享源码使用 `.rasmh` 后缀以区别直接汇编的 `.rasm` 文件
- 汇编模式：`.i386` / `.amd64` 切换 32/64 位模式（默认 `amd64`）；i386 拒绝 64 位寄存器、REX 专用寄存器、`movabs`、`movsxd`、`syscall`、`sysret`、`cr8`、`qword` 操作数及 `[rip]` / `[rel]`；同一写法按模式生成对应编码（绝对寻址、地址大小前缀、`push` / `pop` 默认宽度、i386 `inc` / `dec` 32 位寄存器短编码等）；i386 支持 16 位近跳转与 `far selector:offset` 直接远跳转，amd64 拒绝 16 位近跳转和直接远跳转并使用 `far [mem]` 的 m16:64 远间接跳转
- 数字与表达式：`0x` / `0b` / `0o` / 十进制（支持完整 64 位无符号数）；表达式使用 65 位有符号数求值（符号位 + 64 位无符号位模式），支持 `+ - * /`、括号、一元 `+/-` 与符号替换，溢出或除零报错
- 指令：
  - `mov`、`movabs`、`movzx`、`movsx`、`movsxd`、`lea`
  - `push`、`pop`
  - `cmp`、`test`
  - `add`、`adc`、`sub`、`sbb`、`and`、`or`、`xor`
  - `inc`、`dec`、`neg`、`not`、`mul`、`imul`、`div`、`idiv`
  - `rol`、`ror`、`rcl`、`rcr`、`shl`、`sal`、`shr`、`sar`
  - `jmp`（支持 `short` / `near` / `far` 与可选 `word` / `dword` / `qword` 大小前缀：直接相对近跳转、寄存器/内存近间接跳转、i386 `far selector:offset` 直接远跳转，以及 i386 `far [mem]` m16:16/m16:32 与 amd64 `far [mem]` m16:64 远间接跳转；`ljmp` 等价 `jmp far`）、全部 `jcc` 助记符（支持 `short` / `near`，i386 可用 `word` 选择 rel16）
  - `call`、`ret`、`syscall`、`sysret`、`cpuid`、`cli`、`sti`、`lgdt`（i386 `m16&32`、amd64 `m16&64`，支持 `word` / `dword` / `qword` 大小前缀与完整内存寻址）、`rdmsr`、`wrmsr`
- 操作数：
  - 寄存器：`rax..r15`、`eax..r15d`、`ax..r15w`、`al..r15b`（含 `spl/bpl/sil/dil`；不支持 `ah/ch/dh/bh`）；段寄存器 `cs` / `ds` / `es` / `fs` / `gs` / `ss`（支持 `mov` 与 `push` / `pop`）；控制寄存器 `cr0..cr8`（支持与 32/64 位 GPR 间的 `mov`）
  - 内存：完整 x86-64 寻址，支持 64/32 位基址与变址、scale、绝对 `disp32`、`[rip]`、`[rel expr]`、
    以及 `byte` / `word` / `dword` / `qword` 大小前缀
  - 立即数：常量表达式；含符号表达式第一趟占位并记入修复表，第二趟转换为重定位
- 注释：`//` 单行注释
