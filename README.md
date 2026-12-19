# ranlang 自举记录

目标：不依赖任何外部工具链，从手写二进制开始，自举出汇编器、再自举出高级语言。

本文件记录目前的进度与下一步，不做整体规划。

## 目录

```
00-hello-world/   手写 ELF64 hello world（文档 + 二进制）
01-hex-writer/    手写交互式十六进制写入/加载工具（文档 + 二进制）
02-rasm/          手写汇编器 rasm 的源码 rasm.rasm
rasm              当前版 rasm 可执行文件（16969 字节，支持完整 x86-64 内存寻址、lea、别名、符号表、常量表达式、数字常量、mov/jmp/jcc/call/ret/syscall/sysret）
texted/           用 rasm 源码编写的行列号文本编辑器（源码 texted.rasm + 可执行文件 texted）
```

## 已完成

### 步骤 0：手写 ELF64 x86-64 hello world

- 文件：`00-hello-world/hello-world.hex.txt`、`00-hello-world/hello-world`
- 内容：纯手工编写的 170 字节 ELF64 可执行文件（x86-64 指令集，Linux 系统调用），
  用 `write` 输出 `Hello, World!` 后 `exit(0)`。
- 已验证：可正常输出并返回退出码 0。

### 步骤 1：hex-writer

- 文件：`01-hex-writer/hex-writer.hex.txt`、`01-hex-writer/hex-writer`
- 内容：直接按 x86-64 指令编码手工写出的 2098 字节 ELF64 程序（Linux 系统调用，无 libc，
  除字节数据外全用 64 位寄存器），交互式十六进制写入工具：
  - 提示当前 4 位小写十六进制地址 + ": "，读取空格分隔的 2 位小写十六进制字节
  - 数据行非法（1 位十六进制 / 非法字符等）整行作废，地址不递增
  - `#a <hex>`、`#a +/-<hex>`、`#w <path>`、`#l <path>`、`#s` 命令
  - 向高地址跳转时中间区域补 0；`#s` 每行输出 8 个字节
- 已验证：覆盖写入/作废/绝对与相对地址/补零/文件写出/文件加载/非法命令提示等场景。
- 用途：手工录入二进制；曾用它写出最初的 rasm 二进制（该中间文件后已清理）。

### 步骤 2：rasm（汇编器第一版）

- 文件：`02-rasm/rasm.rasm`（对应的汇编源码）、`rasm`（当前版二进制）。
  原 `rasm.hex.txt` 文本描述已删除。
- 内容：当前为 16969 字节 ELF64 程序（Linux 系统调用，无 libc，除字节数据外全用 64 位寄存器）；
  最初始版本按 x86-64 指令编码手工写出，之后通过自举逐步扩展。当前语言支持：
  - `.u8` / `.u16` / `.u32` / `.u64` 原始数据定义：逗号分隔的一组数字，按指定位宽
    （1/2/4/8 字节）小端序输出；值必须能放进指定位宽
  - 数字常量：`0x` 十六进制（最多 16 位小写 `0-9a-f`）、`0b` 二进制（最多 64 位）、
    `0o` 八进制（最多 22 位）、无前缀十进制（最多 20 位）；立即数、内存常量与数据指令都可用；
    表达式中的数字常量可带前导一元负号；数值溢出或超出位宽会报错
  - 程序符号（symbol）语法：合法符号字符为数字、大小写字母、`_`、`.`，首字符不能是数字；
    一行中从第一个非空格开始到 `:` 之前都是符号内容；`:` 后可跟数据指令、指令、注释，也可以不写。
    定义符号时会把符号名（最多 255 字符）与该时刻的输出偏移（相对文件开头）记录进符号表。
  - 编译期常量表达式：在指令的立即数操作数和内存操作数的常量位置可以写常量表达式；
    表达式中的符号名会替换成该符号定义时相对文件开头的偏移量，然后对整个表达式求值。
    支持 `+ - * /` 四则运算、圆括号改变运算顺序、一元 `+/-`。
    只支持已定义的符号（不支持前向引用）；除法按有符号整数向零截断，除零报错。
  - mov 族指令（Intel 风格，目的操作数在前）：
    - `mov dst, src`：寄存器/内存 -> 寄存器/立即数/内存；内存<-内存非法，
      内存<-立即数必须带大小前缀
    - `movabs dst, src`：64 位寄存器 <- 任意 64 位立即数（强制编码为 B8 imm64）
    - 编码选择：`mov r64, imm` 在有符号 32 位可表示时用 `C7 /0 imm32`，否则用 `B8 imm64`；
      内存位移在 -128..127 内用 disp8，否则用 disp32
    - `movzx` / `movsx`：16/32/64 位寄存器 <- 8/16 位寄存器或内存
    - `movsxd`：64 位寄存器 <- 32 位寄存器或内存
    - 寄存器：`rax..r15`、`eax..r15d`、`ax..r15w`、`al..r15b`（含 `spl/bpl/sil/dil`；
      不支持 `ah/ch/dh/bh`）
    - 立即数：常量表达式（数字支持 `0x` / `0b` / `0o` / 十进制，可用 `+ - * /`、括号、一元符号、符号名）
    - 内存：完整 x86-64 寻址语法：64 位 GPR 基址/变址（也可用 32 位 GPR 并自动加 `0x67` 地址大小前缀，
      不可混用 64/32 位地址寄存器）；支持 `[base]`、`[base + disp]`、
      `[base + index*scale + disp]`、`[index*scale + disp]`、`[disp32]`；scale 为常量表达式且须为
      0x1/0x2/0x4/0x8；变址不能是 `rsp/r12`（或 `esp/r12d`）；位移可用常量表达式/符号；
      支持 `[rip]`、`[rip ± disp]`（字面位移）、`[rip + expr]`（表达式含符号时按目标偏移计算）、
      `[rel expr]`（RIP 相对目标，支持前向符号）；可带大小前缀 `byte` / `word` / `dword` / `qword`
    - 具体编码规则与限制见 `02-rasm/rasm.rasm` 开头注释
    - 已知限制：不支持 `ah/ch/dh/bh`；表达式常量只支持已定义符号（RIP 相对目标除外，支持前向符号）；
      `qword` 内存目标配立即数时，立即数必须是有符号 32 位可表示的值
  - lea 指令：
    - `lea dst, mem`：目标为 16/32/64 位寄存器（分别使用 `0x66`/默认/`REX.W`），源必须为内存操作数
    - 支持上述完整内存寻址语法（含 32 位地址 `0x67` 前缀与 RIP 相对寻址，RIP 目标支持前向符号）
    - 不支持 8 位目标寄存器
  - jmp/jcc 族指令（Intel 风格，相对跳转）：
    - `jmp <目标表达式>`：near 相对跳转 `E9 rel32`；`jmp short <目标表达式>`：short 相对跳转 `EB rel8`
    - `jcc <目标表达式>`：near 条件跳转 `0F 8x rel32`；`jcc short <目标表达式>`：short 条件跳转 `7x rel8`
    - 条件助记符（含同义写法）：`jo/jno`、`jb/jc/jnae`、`jae/jnb/jnc`、`je/jz`、`jne/jnz`、
      `jbe/jna`、`ja/jnbe`、`js/jns`、`jp/jpe`、`jnp/jpo`、`jl/jnge`、`jge/jnl`、`jle/jng`、`jg/jnle`
    - 目标表达式沿用常量表达式语义：符号求值为相对文件开头的偏移量，支持 `+ - * /`、括号与一元符号；
      可写 `near`（默认）或 `short` 前缀；表达式后可用 `//` 注释
    - `jmp/jcc` 目标支持前向符号：解析时先记录修复表项，解析结束后统一求值并回填位移；
      short 位移超出 -128..127、未定义符号、空目标或非法表达式均报 `rasm: error`
      （前向符号支持仅限 jmp/jcc 目标表达式，其它操作数仍要求符号先定义）
  - call/ret/syscall/sysret 指令：
    - `call [near] <目标表达式>`：near 相对调用 `E8 rel32`；目标表达式语义同 `jmp`
      （符号求值为文件偏移），目标支持前向符号（复用修复表）；不接受 `short`
    - `ret`：near 返回 `C3`；`ret <imm16>`：`C2 imm16`（立即数须为 0..0xffff）
    - `syscall`：`0F 05`；`sysret`：`0F 07`
    - 已知限制：暂不支持间接 `call`（寄存器/内存目标）
  - 编译期别名：`alias <名称> = <值>` 必须位于行首（前面可有空格/Tab）；本质是纯文本替换（编译期常量），
    不是真正的常量符号；名称字符集同符号，首字符不能是数字，最多 255 字符；`<值>` 为 `=` 后的剩余部分，
    遇到 `//` 注释或换行结束，末尾空白会去掉，`=` 两侧空白可省略；别名会在后续非注释文本中按完整
    标识符 token 替换，值原样插入、不会二次展开；必须先定义后使用；同名重复定义时保留先定义的
  - `//` 单行注释
  - 用法：`./rasm <in.rasm> <out.bin>`；语法/IO 错误向 stderr 打印 `rasm: error` 并退出 1；
    参数不足打印 usage 并退出 1
- rasm 暂不具备链接 / 生成 ELF 头的功能，因此 `rasm.rasm` 用 `.u8` 原始数据依次给出
  **整个 ELF 文件**（ELF 头 + Program header + 机器码 + 只读数据）。
- `rasm.rasm` 中的原有 58 个标签是真正的符号定义（如 `parse:`、`write_all:`），
  新增的 mov 解析代码也使用符号标签（用于说明与分块边界）。
- 已验证：功能/错误用例（含符号语法各类合法/非法情形）通过。
- 自举链验证（按手工步骤执行）：
  1. 上一版 rasm（1811 字节，不含符号语法）汇编 `02-rasm/rasm.rasm` 得到 `rasm-next`
     （2148 字节，支持符号语法）。
  2. 用 `rasm-next` 汇编同一份 `02-rasm/rasm.rasm` 得到 `rasm-next-new`。
  3. `rasm-next` 与 `rasm-next-new` 逐字节对比完全一致，说明含符号语法的新版 rasm 已到达
     自举不动点：能生成与自身完全相同的二进制。
- rasm 的 mov 编码已补齐与手工版本的兼容性：新增 `movabs`（强制 B8 imm64），
  `mov r64, imm` 在 signed32 可表示时选 C7 imm32、否则 B8 imm64，内存位移优先 disp8。
- 已通过 hex-writer 把 `02-rasm/rasm.rasm` 中的 mov 族机器码替换为真正的汇编语句
  （当前共 665 条 mov/movzx/movsx/movsxd/movabs），其余非 mov 指令仍以
  `.u64/.u32/.u16/.u8` 紧凑给出（源码当前 64943 字节，适应 hex-writer 64 KiB 缓冲区）。
- 已加入符号表与编译期表达式求值：
  - 符号表位于 `0x620000`，变长条目 `[长度(1B), 名字(长度B), 文件偏移(8B)]`，总容量 2 MiB；
    ELF 的 `p_memsz` 已扩到 `0x520000`（映射到 `0x920000`，包含符号表、宏表与展开缓冲区）。
  - 支持在立即数与内存常量位置写 `+ - * /`、括号、一元 `+/-` 常量表达式；符号替换为文件偏移。
  - 已测试：符号查找（含 255 字符长名）、四则运算优先级/括号/负号、内存表达式、除零与未定义符号报错等。
- 已扩展数字常量：新增 `0b` 二进制、`0o` 八进制、无前缀十进制；表达式与数据指令统一支持。
  新数字解析器追加在文件末尾（630 字节），旧 `parse_number` / `parse_value` 入口改为跳转到新代码；
  十六进制最多 16 位、二进制最多 64 位、八进制最多 22 位、十进制最多 20 位，超过 64 位或超出指令位宽报错。
- 已加入编译期别名语法 `alias <名称> = <值>`（替换原来的 `#def`；本质仍是纯文本替换/编译期常量）：
  - 预处理在解析前把 INBUF 展开到 `EXPBUF=0x820000`（1 MiB），再交给原 `parse`；
    旧 `_start` 的 `call parse` 改为 `call preprocess_and_parse`。
  - 宏表位于 `0x612000`（末尾指针 `MACROPTR=0x610370`），变长项
    `[名字长度 qword, 名字, 替换长度 qword, 替换指针 qword]`。
  - 别名替换按完整标识符 token 匹配，不展开注释与数字 token 内部；值不再二次展开。
  - 新增 `detect_alias` 追加 703 字节，`preprocess` 里的 `call detect_def` 改为 `call detect_alias`；
    旧 `#def` 语法不再识别。已验证 `alias X = 0x10`、`alias X=0x10`、注释、空值、错误定义与自举。
- 已把 `02-rasm/rasm.rasm` 中所有 `.u8/.u16/.u32/.u64` 之外的常量改写为最合适进制/常量表达式，
  并在文件开头用 117 个 `alias` 编译期常量定义运行时地址、结构字段偏移、系统调用、文件标志/权限、数值范围、
  x86 编码常量、指令编号与大小等，提升可读性；改写后汇编输出仍与改动前逐字节一致。
- 已把旧区域中仍用 `.u8/.u16/.u32/.u64` 原始数据定义的指令注释加回；为适应 hex-writer 64 KiB 限制，
  长注释只保留反汇编部分，并把连续的原始数据字节用更紧凑的 `.u64/.u32/.u16/.u8` 多值行重新表示。
- 用 `./rasm` 汇编新 `rasm.rasm` 得到的输出与 `./rasm` 逐字节相同（12350 字节），
  自举不动点保持。
- 已用 `texted` 继续补全 `02-rasm/rasm.rasm` 的注释：恢复旧区域被截断的完整中文注释，并为新区域
  所有 `.u8/.u16/.u32/.u64` 原始数据行追加反汇编注释；全部 1392 条原始数据行均已有注释。
  因源码增至 106516 字节（超出 hex-writer 的 64 KiB 缓冲区），本次文本编辑与写回由 `texted` 完成；
  用 `./rasm` 重新汇编仍与 `./rasm` 逐字节一致。
- 已用 `texted` 给 `02-rasm/rasm.rasm` 增加 jmp/jcc 族支持（追加 1103 字节代码与助记符表）：
  - `parse_instr` 入口改为跳转到新分派器；匹配 `jmp` 与全部 jcc 助记符后解析 `short/near` 与目标表达式，
    输出 near/short 操作码并记录修复表项；非分支助记符跳回原 mov 路径。
  - 修复表位于 `FIXTAB=0x920000`（末尾指针 `FIXPTR=0x610378`，项 32 字节：
    `[位移写入地址, 表达式指针, 表达式长度, 位移大小(1/4)]`），ELF `p_memsz` 扩到 `0x620000`
    （映射到 `0xa20000`）；`preprocess_and_parse` 的 `call parse` 改为 `call parse_with_fixups`，
    解析结束后统一求值分支目标并回填 relative 位移。
  - 源码当前 162924 字节；当前根目录 `./rasm` 为 16969 字节可执行文件（含别名、符号表、常量表达式、
    数字常量、mov 族、jmp/jcc 族与 call/ret/syscall/sysret）。已验证全部 jcc 助记符/同义写法、near/short、前向/后向、
    表达式目标、short 越界、未定义符号与非法语法；新 `rasm` 汇编自身源码与自身逐字节一致（自举保持）。
- 已用 `texted` 更新 `02-rasm/rasm.rasm` 与 `texted/texted.rasm`，把全部相对跳转指令替换为
  `jmp`/`jcc` 汇编语句：`rasm.rasm` 共 687 条（另新增目标标签 `parse_instr_cont`），
  `texted.rasm` 共 181 条；跳转目标统一改用已有符号标签引用，保留 short/near 编码。
  - 替换后由当前 `rasm` 重新汇编两份源码，输出与原二进制逐字节一致（`rasm` 13453 字节，
    `texted/texted` 3259 字节）；新增 `rasm` 汇编自身源码仍逐字节一致（自举保持），
    `texted/texted.rasm` 也已用新 `rasm` 重新汇编并写回可执行文件。
  - 当前源码：`02-rasm/rasm.rasm` 129309 字节，`texted/texted.rasm` 36951 字节。
- 已用 `texted` 给 `02-rasm/rasm.rasm` 增加 call/ret/syscall/sysret 支持（追加 823 字节）：
  - `branch_dispatch` 未匹配 jmp/jcc 时的回退由 `jmp parse_instr_cont` 改为 `jmp extra_dispatch`；
    `extra_dispatch` 匹配 `call` / `ret` / `syscall` / `sysret`，都不是时再跳回 `parse_instr_cont`。
  - `call` 解析可选 `near` 与目标表达式，编码 `E8 rel32` 并写入修复表，支持前向符号；
    `ret`/`ret imm16` 编码 `C3`/`C2 iw`；`syscall`/`sysret` 编码 `0F 05`/`0F 07`。
  - ELF `p_filesz` 更新为 `0x37c4 = 14276`；源码 138666 字节；已验证 call 前向/后向、ret/ret imm16、
    syscall/sysret 以及非法操作数、short call、越界 imm16、未定义符号等错误用例；
    新 `rasm` 汇编自身源码逐字节一致（自举保持），`texted.rasm` 仍能汇编出原 `texted/texted`。
- 已用 `texted` 把新增支持的指令替换进两份源码：
  - `02-rasm/rasm.rasm`：替换 call 188 条、ret 94 条、syscall 10 条（无 sysret 实例）；
  - `texted/texted.rasm`：替换 call 68 条、ret 28 条、syscall 12 条；
  - 重新汇编后 `rasm`（14276 字节）与 `texted/texted`（3259 字节）均与替换前逐字节一致，
    新 `rasm` 汇编自身源码仍逐字节一致（自举保持）。
  - 已清理文本指令行上仅重复指令本身的注释，保留补充说明；源码大小：`rasm.rasm` 117463 字节，
    `texted.rasm` 27129 字节。
- 已用 `texted` 给 `02-rasm/rasm.rasm` 增加完整 x86-64 内存寻址支持（追加 2415 字节）：
  - `call parse_mem` 改为 `call parse_mem_full`，`call emit_mem_operand` 改为 `call emit_mem_operand_full`；
    在 4 个编码入口插入 `emit_addr_prefix_hook`（检测 32 位地址并发射 `0x67` 前缀）；
    操作数结构新增 `OP_REL` / `OP_EXPR_PTR` / `OP_EXPR_LEN` / `OP_ADDR32` 字段。
  - 支持 64/32 位 GPR base/index/scale/disp、无基址/绝对 disp32、REX 扩展、特殊基址 `rsp/r12/rbp/r13`；
    修复 scale 解析与基址+变址编码；拒绝非法 scale、`rsp/r12` 变址、混用 64/32 位地址寄存器等。
  - 支持 `[rip]`/`[rip ± disp]`/`[rip + expr]`/`[rel expr]`；含符号的 RIP 目标复用修复表，
    按 `target - 下一条指令偏移` 回填 disp32，支持前向符号，并正确处理 mem,imm 尾部立即数字节。
  - ELF `p_filesz` 更新为 `0x4133 = 16691`；源码 145360 字节；已验证各种寻址编码、32 位地址前缀、
    RIP/rel 前向与后向、错误用例；新 `rasm` 自举一致，`texted.rasm` 汇编结果仍与原 3259 字节一致。
- 已用 `texted` 给 `02-rasm/rasm.rasm` 增加 lea 指令支持（追加 278 字节）：
  - `extra_dispatch` 的回退改为 `jmp lea_dispatch`，匹配 `lea` 后设置 `MNEM_LEA=6` 并跳 `pi_mnem_ok`；
    操作数分发尾部 `jmp die` 改为 `jmp lea_mnem_dispatch`，调用 `encode_lea`。
  - `encode_lea` 生成 `0x66`(16 位目标)、`0x67`(32 位地址)、REX 与 `8D /r`，复用完整内存编码器；
    拒绝 8 位目标、非内存源等错误形式。
  - ELF `p_filesz` 更新为 `0x4249 = 16969`；已验证 16/32/64 位目标、32 位地址前缀、RIP/rel 前向等及错误用例；
    新 `rasm` 自举一致，`texted.rasm` 汇编结果仍与原 3259 字节一致。
- 已用 `texted` 把源码中已有 lea 指令替换为 `lea` 语句：`rasm.rasm` 9 条（含 `[rel branch_table]`），
  `texted.rasm` 13 条（RIP 相对统一改为 `[rel label]` 形式）；重新汇编后 `rasm`（16969 字节）与
  `texted/texted`（3259 字节）均逐字节不变。
- 已为 `rasm.rasm` 与 `texted.rasm` 引入 4 空格缩进：标签、注释和 `alias` 顶格，指令与 `.uXX` 行缩进
  4 空格；重新汇编输出逐字节不变。并在函数/顶层标签与段注释之间补充适当空行（局部标签保持紧凑）。
  当前源码：`rasm.rasm` 162982 字节，`texted.rasm` 30040 字节。
- 当前状态：`02-rasm/` 只保留源码 `rasm.rasm`；中间产物已清理。

### 步骤 3：texted（用 rasm 编写的行列号文本编辑器）

- 文件：`texted/texted.rasm`（30040 字节 rasm 源码）、`texted/texted`（3259 字节 ELF64 可执行文件）。
- 交互：循环打印 `texted> `，从标准输入读取命令；命令行列号均从 1 开始并按字节计数；
  当前实现已放宽载入校验，允许任意字节（包括 UTF-8 中文注释）。
- 命令：
  - `#i <line> <text>`：在 `<line>` 前插入新行（`line` 可为行数+1 以追加）
  - `#a <line> <col> <text>`：在 1-based 行列位置插入文本
  - `#d <line> <col> <count>`：删除同一行内从 `col` 开始的 `count` 个字符
  - `#x <line>`：删除整行
  - `#s`：显示所有行（前缀 `行号: `）
  - `#l <path>`：载入文件（读入临时缓冲后替换当前文本）
  - `#w <path>`：把当前文本原样写入文件
  - `#h`：帮助；`#q`：退出
- 数据模型：文本缓冲区 `0x410000`（容量 1 MiB）用 `\n` 分隔各行；行数 = 换行数 + 1；
  行缓冲 `0x510000`（64 KiB）；状态 `0x520000`（含 `TLEN`）；载入缓冲 `0x530000`（1 MiB）；
  ELF `p_memsz = 0x240000`。
- 源码由 rasm 语法写成：mov 族、lea、jmp/jcc 族、call/ret/syscall 为文本指令，其余为 `.uXX` 原始数据并带反汇编注释；已用
  `./rasm texted/texted.rasm out` 验证与本目录可执行文件逐字节一致。
- 已验证：插入/删除行、按行列插入/删除字符、显示、文件读写、空文件/尾换行、非法命令与越界行列报错等。
- 当前状态：`texted/texted` 可直接运行；源文件与二进制均已通过 hex-writer 写入。

## 开发约定

- 每次修改 rasm、增加新的指令/语法支持并汇编出新的 `rasm` 后，必须立即用新支持把
  `02-rasm/rasm.rasm` 和 `texted/texted.rasm` 中对应的原始字节/旧写法替换为汇编语句，
  再用新 `rasm` 重新汇编两者并验证输出逐字节一致、自举保持。
- 汇编语句的注释不要重复指令本身，只写补充说明。
- 汇编源码统一使用 4 空格缩进：标签、注释和 `alias` 顶格，指令与 `.uXX` 数据行缩进 4 空格。
- 函数/顶层标签之间及段注释前后使用空行分隔，局部标签保持紧凑。

## 下一步

1. 继续扩展 rasm 语法（其他指令、操作数、表达式等，具体方案开始时再补充）。
2. 二进制文件内容的修改/生成仍由 hex-writer 完成；较大的文本源码（如 `rasm.rasm`）可用 texted
   编辑写回；rasm 只负责把源文件汇编成二进制，不改写源文件。
