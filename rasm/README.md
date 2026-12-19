# rasm

`rasm` 是 ranlang 项目中的两趟式 x86-64 汇编器，无 libc，输出 ROBJ v2 可重定位目标文件，
供 `rld` 链接为 ELF64 可执行文件或原始二进制镜像。目标文件格式见 [`../rld/OBJECT_FORMAT.md`](../rld/OBJECT_FORMAT.md)。
项目整体结构见 [`../README.md`](../README.md)，开发约束见 [`../.ai/rules.md`](../.ai/rules.md) 与 [`../AGENTS.md`](../AGENTS.md)。

## 使用

源码位于 `src/`，按模块拆分；直接被汇编的模块使用 `.rasm` 后缀，被 `.include` 的共享定义使用 `.rasmh` 后缀：

- `rasm.rasm`：程序入口、错误处理与基于 `std.io.file` 的文件/进程 I/O 封装
- `preprocess.rasm`：`.include` 与 `alias` 预处理
- `front.rasm`：词法 DFA、token 流、符号表、修复与表达式解析
- `encode.rasm`：字节输出、内存操作数与指令编码器
- `actions.rasm`：操作数解析辅助与分支/调用/数据指令编码入口
- `parser.rasm`：语句/行解析与第一趟主循环
- `object.rasm`：ROBJ 目标文件生成与符号化表达式解析
- `directives.rasm`：汇编器指令解析
- `instructions.rasm`：指令编码
- `tables.rasm`：词法/语法/编码数据表
- `defs.rasmh`：被各模块 `.include` 的共享内存布局、结构与常量定义

自举构建使用当前 `.install/rasm` 分别输出各模块的 ROBJ 目标文件到 `build/rasm/src/`，再由 `.install/rld elf` 链接为可执行文件 `build/rasm/rasm`，与 `.install/rasm` 比较后复制安装：

```sh
mkdir -p build/rasm/src build/std/src/core build/std/src/io build/std/src/mem
for f in rasm preprocess front encode actions parser object directives instructions tables; do
    ./.install/rasm --include-dir std/include "rasm/src/$f.rasm" "build/rasm/src/$f.obj"
done
./.install/rasm std/src/io/file.rasm build/std/src/io/file.obj
./.install/rasm std/src/io/stdio.rasm build/std/src/io/stdio.obj
./.install/rasm std/src/core/mem.rasm build/std/src/core/mem.obj
./.install/rasm std/src/mem/copy.rasm build/std/src/mem/copy.obj
./.install/rasm std/src/mem/compare.rasm build/std/src/mem/compare.obj
./.install/rasm std/src/mem/fill.rasm build/std/src/mem/fill.obj
./.install/rasm std/src/core/text.rasm build/std/src/core/text.obj
./.install/rasm std/src/text.rasm build/std/src/text.obj
./.install/rasm std/src/core/parse.rasm build/std/src/core/parse.obj
./.install/rasm std/src/parse.rasm build/std/src/parse.obj
./.install/rasm std/src/core/unicode.rasm build/std/src/core/unicode.obj
./.install/rasm std/src/unicode.rasm build/std/src/unicode.obj
./.install/rasm std/src/process.rasm build/std/src/process.obj
./.install/rld elf build/rasm/rasm build/rasm/src/rasm.obj build/rasm/src/preprocess.obj build/rasm/src/front.obj build/rasm/src/encode.obj \
    build/rasm/src/actions.obj build/rasm/src/parser.obj build/rasm/src/object.obj build/rasm/src/directives.obj \
    build/rasm/src/instructions.obj build/rasm/src/tables.obj build/std/src/io/file.obj build/std/src/io/stdio.obj \
    build/std/src/core/mem.obj build/std/src/mem/copy.obj build/std/src/mem/compare.obj build/std/src/mem/fill.obj \
    build/std/src/core/text.obj build/std/src/text.obj build/std/src/core/parse.obj build/std/src/parse.obj \
    build/std/src/core/unicode.obj build/std/src/unicode.obj build/std/src/process.obj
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

- 输出内容为 ROBJ v2 目标文件：文件头、连续镜像、导出表、重定位表与字符串表。
- 所有 `label:` 均进入导出表，`value` 为镜像内相对偏移，`size` 为到下一个符号或镜像末尾的长度；默认 `flags = 0`，通过 `.export` 标记为 `GLOBAL`。
- `.extern` 不进入导出表，只用于汇编期声明与校验；链接阶段仍由 `rld` 按重定位目标符号名解析其他对象的 `GLOBAL` 导出符号。
- 含符号修复表达式必须化简为“单个符号 + 常量加数”，再按修复类型生成 `R_ABS*`、`R_S32`、`R_PC8` 或 `R_PC32` 重定位；
  多符号或无法化简的形式报错。
- 相对重定位的 `addend` 已包含字段宽度及后续立即数字节长度（如 `call rel32` 为 `-4`）。
- `.address` 导致的非线性符号地址会被拒绝；符号值必须线性落在镜像范围内。

## 两趟流程

1. 第一趟：include 与 alias 预处理 → 词法分析 → token 递归下降解析；定义符号并输出镜像字节，含符号表达式先输出占位值并记录修复表。
2. 第二趟：生成导出表、重定位表、字符串表和文件头，并校验导出符号、重定位范围与表达式可化简性。

## 支持内容

- 数据定义：`.u8` / `.u16` / `.u32` / `.u64` 原始数据；值按位宽小端输出；每项也可写成 `res(n)`，按当前位宽预留 `n` 个零，`n` 为常量表达式且不能为负
- 地址设置：`.address [+]<表达式>` 设置符号地址计数器，后续符号基于当前基地址；无 `+` 设置绝对地址，有 `+` 相对当前地址增加指定数值，表达式求出负数时报错；对象模式要求符号地址保持线性，非零基地址报错
- 对齐：`.align <表达式>` 用零字节填充当前符号地址到最近的 `<表达式>` 倍数对齐边界，对齐值必须为正
- 字符串：
  - `.str "..."`：转义字符串，支持 C/C++ 转义字符（简单转义、1–3 位八进制、`\x` 十六进制、`\uXXXX` / `\UXXXXXXXX` UTF-8）；输出原始字节，不附加终止符，使用处显式给出长度
  - `.rstr #*"..."#*`：原始字符串，两侧 `#` 数量相同（可为 0），内容原样输出且可跨行；所有字符串数据均不附加终止符，使用处显式给出长度
- 符号与别名：`label:` 程序符号；`.export 符号[,符号...]` 将符号标记为 `GLOBAL`（可在定义前后出现）；`.extern 符号[,符号...]` 声明定义在其他 ROBJ 中的外部符号（不进入导出表；本地定义不得与其同名；重定位符号必须已定义或已声明）；`alias 名称 = 值` 编译期纯文本替换
  - 符号名可包含 `.`（不能以 `.` 开头，行首 `.` 保留给汇编器指令），可利用 `模块.符号` 的形式实现命名空间
- 包含：`.include "<path>"` 在预处理阶段读取目标文件（相对路径先按当前正在汇编的源码文件所在目录解析，支持嵌套；以 `/` 开头按绝对路径；相对路径找不到时按 `--include-dir` 指定目录顺序搜索），并将内容插入指令位置；被包含文件中的 `alias` 也会生效；被包含的共享源码使用 `.rasmh` 后缀以区别直接汇编的 `.rasm` 文件
- 汇编模式：`.i386` / `.amd64` 切换 32/64 位模式（默认 `amd64`）；i386 拒绝 64 位寄存器、REX 专用寄存器、`movabs`、`movsxd`、`syscall`、`sysret`、`cr8`、`qword` 操作数及 `[rip]` / `[rel]`；同一写法按模式生成对应编码（绝对寻址、地址大小前缀、`push` / `pop` 默认宽度、i386 `inc` / `dec` 32 位寄存器短编码等）
- 数字与表达式：`0x` / `0b` / `0o` / 十进制（支持完整 64 位无符号数）；表达式使用 65 位有符号数求值（符号位 + 64 位无符号位模式），支持 `+ - * /`、括号、一元 `+/-` 与符号替换，溢出或除零报错
- 指令：
  - `mov`、`movabs`、`movzx`、`movsx`、`movsxd`、`lea`
  - `push`、`pop`
  - `cmp`、`test`
  - `add`、`adc`、`sub`、`sbb`、`and`、`or`、`xor`
  - `inc`、`dec`、`neg`、`not`、`mul`、`imul`、`div`、`idiv`
  - `rol`、`ror`、`rcl`、`rcr`、`shl`、`sal`、`shr`、`sar`
  - `jmp`、全部 `jcc` 助记符（支持 `short` / `near`）
  - `call`、`ret`、`syscall`、`sysret`、`cpuid`
- 操作数：
  - 寄存器：`rax..r15`、`eax..r15d`、`ax..r15w`、`al..r15b`（含 `spl/bpl/sil/dil`；不支持 `ah/ch/dh/bh`）；段寄存器 `cs` / `ds` / `es` / `fs` / `gs` / `ss`（支持 `mov` 与 `push` / `pop`）；控制寄存器 `cr0..cr8`（支持与 32/64 位 GPR 间的 `mov`）
  - 内存：完整 x86-64 寻址，支持 64/32 位基址与变址、scale、绝对 `disp32`、`[rip]`、`[rel expr]`、
    以及 `byte` / `word` / `dword` / `qword` 大小前缀
  - 立即数：常量表达式；含符号表达式第一趟占位并记入修复表，第二趟转换为重定位
- 注释：`//` 单行注释
