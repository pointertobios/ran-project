# ranlang

ranlang 是一个从零开始的自举式工具链项目：不依赖外部汇编器、链接器、编译器或脚本工具，
从手写 ELF64 二进制出发，逐步用自身工具链编写汇编器 `rasm` 与文本编辑器 `texted`。
项目中的源码、二进制以及验证过程都尽量只使用仓库自身产物完成。

## 目录结构

- `00-hello-world/`：手写 ELF64 x86-64 hello world（可执行文件与十六进制说明）
- `02-rasm/rasm.rasm`：汇编器 `rasm` 的源码
- `rasm`：由 `02-rasm/rasm.rasm` 自举生成的当前可执行文件
- `texted/texted.rasm`、`texted/texted`：用 rasm 源码编写的行列号文本编辑器及其可执行文件
- `.ai/rules.md`、`AGENTS.md`：开发硬约束、工作流程与汇编代码风格

## 工具链与开发流程

1. `00-hello-world/` 保存最初手写的 ELF64 可执行文件与十六进制说明。
2. `rasm` 是两趟式 x86-64 汇编器，无 libc，直接输出包含 ELF64 头、程序头、机器码与只读数据的完整 ELF 文件。
3. `texted` 是用 rasm 语法写成的文本编辑器，用于手工维护和较大源码的写回。
4. 主流程为：修改 `02-rasm/rasm.rasm` → 用当前 `rasm` 汇编出新版 `rasm` → 用新支持替换两份源码中的原始字节/旧写法 →
   用新 `rasm` 重新汇编并验证逐字节一致；`texted/texted.rasm` 同理使用 `rasm` 构建。

自举与一致性验证：

```sh
./rasm 02-rasm/rasm.rasm out && cmp out rasm
./rasm texted/texted.rasm out && cmp out texted/texted
```

详细开发规则见 `.ai/rules.md` 与 `AGENTS.md`。

## rasm 当前支持

`rasm` 为 27812 字节的无 libc ELF64 可执行文件，语法概览：

- 数据定义：`.u8` / `.u16` / `.u32` / `.u64` 原始数据；值按位宽小端输出，支持表达式与符号修复；每项也可写成 `res(n)`，按当前位宽预留 `n` 个零，`n` 为常量表达式且不能为负
- 地址设置：`.address [+]<表达式>` 设置符号地址计数器，后续符号基于当前基地址；无 `+` 设置绝对地址，有 `+` 相对当前地址增加指定数值，表达式求出负数时报错
  - 注意：使用了 `.address` 的文件，末尾 `file_end:` 表示带基地址的符号地址，
    不再是从 0 开始的纯文件大小/偏移，不能直接按文件末尾偏移使用
- 对齐：`.align <表达式>` 用零字节填充当前符号地址到最近的 `<表达式>` 倍数对齐边界，对齐值必须为正
- 字符串：
  - `.str "..."`：转义字符串，支持 C/C++ 转义字符（简单转义、1–3 位八进制、`\x` 十六进制、`\uXXXX` / `\UXXXXXXXX` UTF-8）
  - `.rstr #*"..."#*`：原始字符串，两侧 `#` 数量相同（可为 0），内容原样输出且可跨行
- 符号与别名：`label:` 程序符号；`alias 名称 = 值` 编译期纯文本替换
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
  - 立即数：常量表达式；含符号表达式在第一趟占位并记入修复表，第二趟按完整符号表回填
- 注释：`//` 单行注释
- 用法：`./rasm <in.rasm> <out.bin>`；语法或 IO 错误输出 `rasm: error` 并退出 1

## texted

`texted` 是行列号文本编辑器，行号与列号均从 1 开始并按字节计数，用于通过自身工具链编辑源码：

- `#i <line> <text>`：在 `<line>` 前插入新行（`line` 可为行数 + 1）
- `#a <line> <col> <text>`：在指定行列位置插入文本
- `#d <line> <col> <count>`：删除同一行内从 `col` 开始的 `count` 个字符
- `#x <line>`：删除整行
- `#s`：显示所有行
- `#l <path>`：载入文件
- `#w <path>`：写出文件
- `#h`：帮助；`#q`：退出

## 开发约定

- 仅使用仓库自身工具链与产物：不使用外部汇编器、链接器、反汇编器、编译器、objcopy/objdump 或脚本工具生成/修改源码。
- 文本源码修改通过 `texted/texted` 手工完成；`rasm` 只负责汇编源文件，不改写源文件。
- 每次为 `rasm` 增加指令或语法支持并汇编出新版后，立即用新支持替换 `02-rasm/rasm.rasm` 与
  `texted/texted.rasm` 中对应的原始字节/旧写法，再重新汇编两者并验证逐字节一致与自举保持。
- 汇编源码统一 4 空格缩进：标签、注释与 `alias` 顶格，指令与 `.uXX` 数据行缩进 4 空格；
  函数/顶层标签之间及段注释前后空行分隔，局部标签保持紧凑；指令注释只补充说明，不重复指令本身。

## 下一步

- 继续扩展 `rasm` 的指令、操作数与表达式支持。
- 保持 `rasm.rasm` 与 `texted.rasm` 的自举不动点，以及两个可执行文件与源码逐字节对应。
