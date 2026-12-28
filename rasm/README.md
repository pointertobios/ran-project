# rasm

`rasm` 是 ran-project 的两趟式 x86-64 汇编器，无 libc，输出 ELF64 `ET_REL` 可重定位目标文件，供 `rld` 链接为
ELF64 可执行文件或原始二进制镜像。目标文件格式见 [`../rld/OBJECT_FORMAT.md`](../rld/OBJECT_FORMAT.md)。
项目整体结构见 [`../README.md`](../README.md)，开发约束见 [`../.ai/rules.md`](../.ai/rules.md) 与
[`../AGENTS.md`](../AGENTS.md)。

## 使用

```sh
./.install/rasm [--include-dir <dir>]... <in.rasm> <out.obj>
```

- `--include-dir <dir>` 可多次指定。
- `.include` 相对路径先按当前源码文件所在目录解析，找不到时按 `--include-dir` 的顺序搜索。
- 语法或 I/O 错误输出 `rasm: error` 并退出 1。

## 源文件与模块

源码位于 `src/`。直接被汇编的模块使用 `.rasm`，被 `.include` 的共享定义使用 `.rasmh`。

### 入口与预处理

- `main.rasm`：入口、错误处理与基于 `std.io.file` 的文件/进程 I/O 封装。
- `front/preprocess.rasm`：`.include`、`alias` 与词法作用域预处理。

### 前端与语句解析（`front/`）

- `front/lexer.rasm`：词法 DFA、token 流与 UTF-8 标识符辅助。
- `front/lookup.rasm`：token 缓冲、寄存器/指令表查找与前缀词识别。
- `front/symbols.rasm`：符号定义与查找、修复记录与补丁范围检查。
- `front/expr.rasm`：编译期常量表达式、符号引用与修复表达式文本记录。
- `front/parser.rasm`：语句/行解析与第一趟主循环。
- `front/directives.rasm`：汇编器指令解析。
- `front/actions.rasm`：操作数解析辅助与分支/调用/数据指令编码入口。

### 编码与目标文件

- `isa/tables.rasm`：词法、语法与编码数据表。
- `isa/instructions.rasm`：指令编码。
- `isa/encode.rasm`：字节输出、内存操作数与指令编码器。
- `object/poly_expr.rasm`：符号化一次多项式表达式求值与常量归约。
- `object/elf.rasm`：ELF64 `ET_REL` 目标文件生成；文件头、节头、符号表大小/记录、重定位记录与字符串表写入调用 `elf-ran` 库（生成的 `build/elf-ran/include/elf/elf.rasmh` 与 `libelf_ran.ranlib`）。

### 共享定义与内存

- `defs.rasmh`：共享动态缓冲区描述符、结构、常量与 `alias` 定义。
- 输入源、include 文件、预处理输出、命名段输出、符号/修复/外部表与 token 缓冲均通过 `std.mem.allocate`
  按需增长，缓冲区描述符采用 `{end, cap, base}` 布局，不依赖固定地址上限。

## 汇编语义

### 段、数据与对齐

- **段声明与切换**：`.section <name>` 选择当前段；段名规则与符号相同，不赋予 `.text`/`.data`/`.bss` 等
  惯用名任何特殊语义。没有默认段：必须先显式 `.section` 才能定义符号、输出字节或使用 `.align`/`res(n)`，
  否则报错；重复 `.section` 同名段即切回该段；空段不写入对象文件。
- **段属性外置**：`.section` 只指定段名，不携带加载性、读写执行权限、`progbits`/`nobits`、VMA 或输出
  对齐；这些由链接脚本在最终链接时指定。`.address` 指令已移除，源码中出现时按未知指令报错。
- **数据定义**：`.u8` / `.u16` / `.u32` / `.u64` 按位宽小端输出原始数据；每项也可写成 `res(n)`，按当前
  位宽写入 `n` 个零字节（`n` 为非负常量表达式）；所有数据写入当前段。
- **对齐**：`.align <表达式>` 作用于当前段，用零字节填充到最近的 `<表达式>` 倍数边界；对齐值必须是正的
  2 的幂。对象段内部对齐需求初始为 0，`.align` 将其更新为 `max(当前需求, 对齐值)`；写对象时若需求仍为 0 则使用默认 `16`，否则使用该最大值。

### 字符串

- `.str "..."`：转义字符串，支持 C/C++ 转义（简单转义、1–3 位八进制、`\x` 十六进制、`\uXXXX` /
  `\UXXXXXXXX` UTF-8），输出原始字节，不追加终止符。
- `.rstr #*"..."#*`：原始字符串，两侧 `#` 数量相同（可为 0），内容原样输出且可跨行。
- 所有字符串数据都由使用处显式给出长度，不附加终止符。

### 符号、别名与作用域

- **基础符号**：`label:` 定义符号，保存 `(当前段, 段内偏移)`；`.export` 标记 `STB_GLOBAL`；`.extern`
  声明未定义外部符号。没有 `.reserve` 指令；链接期 GC 保留由链接脚本 `keep` 显式指定。
- **导出与外部符号**：
  - `.export 符号[,符号...]` 可在定义前后出现；导出符号为 `STB_GLOBAL`，其余已定义符号为 `STB_LOCAL`。
  - `.extern 符号[,符号...]` 不进入导入表；本地定义不得与其同名；重定位符号必须已定义或已声明。
  - 被重定位引用的未定义外部符号以 `SHN_UNDEF`、`STB_GLOBAL` 写入对象符号表。
  - `.extern` 只能用于会生成重定位的表达式（指令立即数、分支/RIP 相对、数据值等）；未在本文件定义的
    `.extern` 符号不能参与常量求值（`.align`、`res(n)`、寻址比例等），否则报错。
- **`alias` 替换**：`alias 名称 = 值` 为编译期纯文本替换。`{` / `}` 划定词法作用域，`alias` 仅在所在
  作用域及其嵌套作用域生效；同作用域内后定义遮蔽先定义，嵌套作用域遮蔽外层。花括号在预处理阶段移除；
  字符串、注释与原始字符串中的花括号不参与作用域。
- **栈上变量约定**：在对应 `{ }` 作用域内用 `alias` 命名栈槽（如 `alias SAVE = rsp + 8`），使用处按
  全局变量风格通过 `[别名]` 或直接别名引用；作用域块写在函数标签内部，不包裹 `.export` 与函数符号；
  除序言/尾声保存 callee-saved 寄存器外，不保留匿名栈槽。
- **符号字符集**：允许 ASCII 字母、数字、`_`、`.`，以及原本无语义的可见 ASCII 字符（如 `$`、`@`、
  `<`、`>`、`?`、`!`、`%`、`&`、`'`、`;`、`\`、`^`、反引号、`|`、`~`）和非 ASCII 可见 UTF-8 字符。
  半角冒号 `:` 仍是标签分隔符；空白、控制字符、`"`、`#`、`/`、括号、逗号、`+`、`-`、`*`、`=` 等保留
  原有语法语义；UTF-8 严格校验，首字符不能是 ASCII 或 Unicode 数字；行首 `.` 保留给指令，符号内 `.`
  可用于 `模块.符号` 命名空间。

### 包含文件

- `.include "<path>"` 在预处理阶段读取目标文件并插入到指令位置。
- 相对路径先按当前正在汇编的源码文件目录解析，支持嵌套；以 `/` 开头按绝对路径；找不到时按
  `--include-dir` 目录顺序搜索。
- 被包含文件内的 `alias` 同样生效，并受当前作用域约束。
- 共享源码使用 `.rasmh` 后缀，以区别于直接汇编的 `.rasm`。

### 模式、数字与表达式

- `.i386` / `.amd64` 切换 32/64 位模式，默认 `amd64`。
  - `i386` 拒绝 64 位寄存器、REX 专用寄存器、`movabs`、`movsxd`、`syscall`、`sysret`、`cr8`、`qword`
    操作数及 `[rip]` / `[rel]`。
  - 同一写法按模式生成对应编码（绝对寻址、地址大小前缀、`push`/`pop` 默认宽度、i386 `inc`/`dec`
    32 位寄存器短编码等）。
  - `i386` 支持 16 位近跳转与 `far selector:offset` 直接远跳转；`amd64` 拒绝这两种写法，并使用
    `far [mem]` 的 m16:64 远间接跳转。
- 数字支持 `0x` / `0b` / `0o` / 十进制，覆盖完整 64 位无符号数。
- 表达式使用 65 位有符号数求值（符号位 + 64 位无符号位模式），支持 `+ - * /`、括号、一元 `+/-` 与
  符号替换；溢出或除零报错。

### 指令支持

- **数据传送**：`mov`、`movabs`、`movzx`、`movsx`、`movsxd`、`lea`；`push`、`pop`。
- **比较与算术**：
  - `cmp`、`test`。
  - `add`、`adc`、`sub`、`sbb`、`and`、`or`、`xor`。
  - `inc`、`dec`、`neg`、`not`、`mul`、`imul`、`div`、`idiv`。
  - `rol`、`ror`、`rcl`、`rcr`、`shl`、`sal`、`shr`、`sar`。
- **控制流与系统**：
  - `jmp` 支持 `short` / `near` / `far` 与可选 `word` / `dword` / `qword` 前缀：直接相对近跳转、
    寄存器/内存近间接跳转、i386 `far selector:offset` 直接远跳转、i386 `far [mem]` m16:16/m16:32
    与 amd64 `far [mem]` m16:64 远间接跳转；`ljmp` 等价 `jmp far`。
  - 全部 `jcc` 助记符，支持 `short` / `near`，i386 可用 `word` 选择 rel16。
  - `call`、`ret`、`syscall`、`sysret`、`cpuid`、`cli`、`sti`、`rdmsr`、`wrmsr`、`iretq`。
  - `lgdt`/`lidt` 支持 `word` / `dword` / `qword` 前缀与完整内存寻址（i386 m16&32，amd64 m16&64）。
- **原子与内存屏障**：
  - `xchg`、`xadd`、`cmpxchg`（r/m 与 reg，8/16/32/64 位）。
  - `cmpxchg8b [mem]`、`cmpxchg16b [mem]`（后者仅 amd64）。
  - `mfence`、`lfence`、`sfence`。
  - `lock` 前缀仅对内存目标原子指令以及 `add/or/adc/sbb/and/sub/xor`、`inc/dec/not/neg` 的内存形式有效。

### 操作数

- **寄存器**：`rax..r15`、`eax..r15d`、`ax..r15w`、`al..r15b`（含 `spl/bpl/sil/dil`；不支持
  `ah/ch/dh/bh`）；段寄存器 `cs`/`ds`/`es`/`fs`/`gs`/`ss`（支持 `mov` 与 `push`/`pop`）；控制寄存器
  `cr0..cr8`（支持与 32/64 位 GPR 间的 `mov`）。
- **内存**：完整 x86-64 寻址，支持 64/32 位基址与变址、scale、绝对 `disp32`、`[rip]`、`[rel expr]`，
  以及 `byte` / `word` / `dword` / `qword` 大小前缀。
- **立即数**：常量表达式；含符号表达式第一趟占位并记入修复表，第二趟转换为重定位。
- **注释**：`//` 单行注释。

## 目标文件输出

输出为 ELF64 `ET_REL` 可重定位目标文件（64 位小端 x86-64），只包含项目使用的子集：命名数据段节、
`SHT_RELA`、`.symtab`、`.strtab`、`.shstrtab` 与节头表；格式详见
[`../rld/OBJECT_FORMAT.md`](../rld/OBJECT_FORMAT.md)。

- **数据段**：每个命名段成为一个 `SHT_PROGBITS` 节，`sh_flags = 0`；段内对齐需求初始为 0 并按 `.align` 取最大，
  输出时若仍为 0 则使用默认 `16`，否则使用该最大值；`SHT_NOBITS` 只由链接脚本在最终链接时指定。无字节且无符号的空段不写入。
- **符号表**：所有已定义符号（含局部符号）写入 `.symtab`，`st_value` 为段内偏移，`st_size` 为到同段
  下一个已定义符号或段末尾的长度；被重定位引用的未定义外部符号以 `SHN_UNDEF`/`STB_GLOBAL` 写入。
- **重定位与表达式**：第二趟把符号表达式归约为常量或单个 `S + A` / `S + A - P` 重定位。同段符号差等
  基址系数全为 0 的表达式求值为常量；否则必须恰好一个不同段或未定义符号组的总系数为 1，其余为 0。
  系数不为 1、多个不同符号同时具有非零净系数、符号乘除等不可归约形式报错；仅使用标准
  `R_X86_64_8/16/32/64`、`32S`、`PC8/16/32` 类型。
- **重定位加数**：相对重定位的 `addend` 已包含字段宽度及后续立即数字节长度（如 `call rel32` 为 `-4`、
  short 分支为 `-1`、16 位相对为 `-2`、RIP 相对为 `-(4 + k)`）。
- **无 `.address` 地址映射**：符号与重定位只保存段内偏移，最终地址由链接脚本 `vaddr` 与段内偏移计算。

## 两趟流程

1. **第一趟**：include 与 alias 预处理 → 词法分析 → token 递归下降解析；必须先用 `.section` 选择当前段，
   定义符号并写入当前段字节，含符号表达式先输出占位值并记录修复表。
2. **第二趟**：归约符号表达式，生成 ELF64 `ET_REL` 的节内容、`.symtab`/`.strtab`、`.rela<段名>`、
   `.shstrtab` 与节头表，并校验导出符号、重定位范围与表达式可归约性。
