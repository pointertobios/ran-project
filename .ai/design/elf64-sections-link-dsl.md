# rasm/rld 段支持、ELF64 目标格式与链接脚本 DSL 设计（草案）

> 状态：已审核通过并已实现；实现细节以当前源码与各 README 为准。

## 1. 目标与非目标

### 目标

1. `rasm` 引入命名段（section），用段切换取代 `.address` 的地址跳跃；符号改为“段 + 段内偏移”。
2. 完全移除 `ROBJ` 格式：`rasm` 输出 ELF64 `ET_REL`，`rld` 只解析这一 ELF64 子集，`rld ranlib` 合并输出同样是 ELF64 `ET_REL`。
3. ELF 输出/解析只实现本项目用到的部分，不引入完整 ELF 支持（动态链接、重定位压缩、组、COMDAT、TLS、GOT/PLT、调试信息等）。
4. 为 `rld` 设计用于描述链接布局的 DSL（链接脚本），支持：
   - 输出段顺序与输入段匹配；
   - 每个输出段的属性：是否加载（`load`/`noload`）、读/写/执行权限（`perm`）、是否预留空间段（`type nobits`）、对齐与虚拟地址（VMA）；
   - 虚拟地址（VMA）与文件布局分离，覆盖内核低地址代码 + 高地址代码共用连续物理镜像的场景；
   - 入口、GC 根保留、段丢弃；
   - ELF 输出按输出段权限与 `VMA - file_offset` 映射自动生成多个 `PT_LOAD`，并写出 ELF 节头（section header table）和 `.shstrtab`。
5. 支持 `SHT_NOBITS`：由链接脚本指定输出段 `type nobits`；`elf` 输出不占文件字节并计入 `p_memsz`，`raw` 输出按零字节展开。
6. 项目段命名规范：`code`（可执行代码）、`data`（可读写数据）、`rodata`（只读数据）、`reserve`（预留空间）；不加载段名称自由设计。该规范只用于本项目（工具链/ranlang 程序等），**不约束 `metaverse` 内核，也不要求重构 `metaverse` 或保证其可构建**。
7. ranlang 输出可执行文件增加加载型的只读 `init_table` 段：存放全局初始化函数地址数组（每项 8 字节，指向 `code` 段中签名为 `fn();` 的函数），末项为 0；`linux_startup` 在进入 `main` 前按顺序遍历调用。
8. 保留现有主要语义：标准重定位、表达式（按 ELF 可表达性收敛）、按符号区间的未使用代码剔除、`ranlib` 合并、自举构建流程。

### 非目标（首版明确不做）

- **不提供默认链接脚本**：`rld elf`/`rld raw` 必须显式提供链接脚本 `--script <file>`；没有脚本时直接报错。纯汇编程序（包括现有工具与测试）都要自带链接脚本，脚本中明确指定每个输出段是否加载、读写执行权限、是否 `nobits`、对齐与地址。
- **`metaverse` 内核不在本次范围内**：段命名规范不约束 `metaverse`；不修改 `metaverse` 源码/构建，也不保证其在本轮重构后能成功构建（移除 `.address` 会使其旧源码暂时无法汇编，这是已知的范围内外影响）。
- 不沿用 ELF 的常用段名语义：`.text`/`.data`/`.bss` 等名字没有特殊含义；rasm 与 ranlib 不携带、不推断最终段属性，所有最终段属性由链接脚本指定后再映射到 ELF 输出字段。
- rasm 只输出 `SHT_PROGBITS` 数据段；`SHT_NOBITS` 只由链接脚本在最终链接时指定（rld 解析/ranlib 仍可接受已有 ELF 对象中的 NOBITS 段并保持类型）。
- `elf` 可执行文件的节头只包含输出段和 `.shstrtab`；不写可执行文件的 `.symtab`/`.strtab`/`.rela`。
- 不提供显式 `segment`/`PHDRS` 链接脚本语法：`PT_LOAD` 分段由输出段顺序、权限、`VMA - file_offset` 映射与 NOBITS 位置自动推导（避免增加 DSL 复杂度）。
- 不支持 `SHN_COMMON`、弱符号、`SHT_REL`、段组、归档文件（`.a`）。
- `ranlib` 不接受链接脚本，也不做布局/GC/重定位解析：仅按输入顺序合并同名段及其符号、重定位表。
- `ranlib` 仍表示“合并多个 `ET_REL` 为一个 `ET_REL`”，不是 Unix `ar`。
- 链接脚本首版不支持函数调用式表达式、输入文件列表、链接期 PROVIDE 符号（保留扩展空间）。

## 2. 总体模型

- **汇编输入模型**：源文件由若干命名段组成；每个段有独立的字节流、段内位置计数器和内部最大对齐需求；段没有语义属性。
- **符号**：定义符号保存 `(section, offset)`，不再保存“当前全局地址”。外部引用是未定义全局符号。
- **重定位**：每个段有该类段的重定位表；重定位项针对段内偏移，使用标准 ELF `Rela` 语义 `S + A` 或 `S + A - P`。
- **链接模型**：
  1. 解析各输入对象的段、符号与重定位；
  2. 按链接脚本把输入段匹配到输出段，或丢弃；
  3. 在输入段内执行符号区间 GC 并压紧；
  4. 计算输出段大小、类型、对齐、文件偏移与虚拟地址；
  5. 解析符号地址、回填重定位；
  6. 输出 `raw`、`elf` 可执行文件，或 `ranlib` 合并的 ELF 对象。
- **VMA 与文件偏移分离**：
  - 每个输出段有链接脚本指定的 `load/noload`、`perm`（读/写/执行）、`type`（progbits/nobits），以及 VMA（符号与重定位使用的最终地址）、内存大小、文件内容和文件偏移。`SHT_NOBITS` 输出段有内存大小但没有文件内容（`raw` 模式例外，见 5.4）。
  - `raw` 输出按输出段顺序连续写文件，VMA 可由脚本任意指定；这直接取代原来的 `.address` 地址跳跃。
  - `elf` 输出可有多 `PT_LOAD`，加载段按权限与 `VMA - file_offset` 映射及 NOBITS 位置自动分组；允许非连续 VMA。
  - `elf` 输出包含节头表和 `.shstrtab`，用于描述最终输出段；`load`/`perm` 映射到 ELF 的节头标志与程序头权限字段。

## 3. rasm 段模型与语法

### 3.1 段声明与切换

新增指令，**只指定一个段名**，不携带任何段属性：

```rasm
.section <name>
```

- `<name>` 使用与符号相同的可见字符规则；段名是任意名字，不赋予 `.text`/`.data`/`.bss` 等惯用名任何特殊语义。
- **没有隐含默认段**：源文件必须先用 `.section <name>` 显式选择当前段；在尚未选择当前段时定义符号、输出字节、使用 `.align`/`res(n)` 等均报错。所有源码（包括工具链和 ranlang 生成代码）都要显式写 `.section code`/`data`/`rodata`/`reserve` 等声明。
- 不在这里指定是否加载、读写执行权限、`progbits/nobits`、VMA、输出对齐等属性；这些最终段属性全部由链接脚本在链接为最终 `elf`/`raw` 时指定（见第 6 节）。
- 重复 `.section` 同名段即切换回该段；段名区分按字节精确比较。
- 空段（无字节且无符号）不写入对象文件。
- `.address` 指令删除；源码中出现 `.address` 按未知指令报错。

### 3.2 段内位置、对齐与数据

- `.align <expr>` 作用于**当前段**：把段内偏移补齐到 `<expr>` 的倍数并写零。参数必须是正的 2 的幂；当前仓库中的 `8/16/4096` 均符合。首版不再接受任意正整数作为对齐值。
- rasm 对象段只保存内容、符号与重定位；不因 `.section` 产生最终属性，对象段 `sh_flags = 0`。段内对齐需求初始为 0，`.align <expr>` 将其更新为 `max(当前需求, expr)`；写对象时若需求仍为 0 则使用默认 16，否则使用该最大值。最终输出段对齐取链接脚本 `align`（省略时默认 16）与所有匹配输入段 `sh_addralign` 的最大值（见 6.3；脚本显式值偏小时打印 warning）。
- `.u8/.u16/.u32/.u64`（值表达式）、`.str`/`.rstr`、`res(n)` 均写入当前段；`res(n)` 写入 `n` 个零字节。
  - `SHT_NOBITS` 不在 rasm 中产生；若某段最终被链接脚本指定为 `nobits`，链接器会要求该段匹配到的输入内容全为零（见 5.4）。
- 段内相对差（如 `label_end - label_start`）在同一段内可以汇编期求值；跨段不可消去。

### 3.3 符号与表达式

- `label:` 记录 `(当前段, 当前段内偏移)`。
- `.export` 标记 `STB_GLOBAL`；`.extern` 声明未定义外部符号。没有 `.reserve` 指令；GC 保留由链接脚本 `keep` 显式指定（见第 6 节）。
- 表达式在第二趟按以下规则归约为一个重定位或常量：
  - 对每个已定义符号 `S = 段基址 + 段内偏移`；同一段符号的和可以合并为“段基址系数 + 常量”；
  - 若所有段的基址系数都为 0，表达式是常量（例如同段符号差）；
  - 否则必须恰好只有一个“基址组”的总系数为 1，且其余为 0；此时可用该组内任一组内可见符号加调整后的常量，表示为标准 ELF 的 `S + A` / `S + A - P`；
  - 系数不为 1（如 `-S`、`2*S1 - S0` 且净系数不为 1）、多个不同段/未定义符号同时具有非零净系数、符号乘除等，报错。
- 这取代旧的“多符号一次多项式重定位表”。同段符号差、`symbol + 常量`、`常量 + symbol - 同段符号` 等仍可用；旧测试中的多数多项式表达式若可归约仍可表达，不能归约的取消支持。
- 相对重定位（PC 相对）的常量加数约定保持不变：`call rel32` 的 addend 含 `-4`，short 分支含 `-1`，16 位相对含 `-2`，RIP 相对含 `-(4 + k)`。

### 3.4 示例

原内核入口：

```rasm
.address IMAGE_BASE
...
.address + HIGH_DELTA
```

改为：

```rasm
.section .low
...
.section .high
...
```

低地址代码与高地址代码分别成为两个段；两者的段属性、VMA 与连续物理镜像的对应关系全部由链接脚本描述，不再在源码里改地址计数器或声明段属性。

## 4. rasm 输出的 ELF64 ET_REL 子集

### 4.1 文件结构

- ELF 头 64 字节，字段：
  - `e_ident`：`ELFCLASS64`、`ELFDATA2LSB`、版本 1、OSABI 0；
  - `e_type = ET_REL (1)`，`e_machine = EM_X86_64 (62)`，`e_version = 1`；
  - `e_entry = 0`，`e_phoff = 0`，`e_phnum = 0`，`e_phentsize = 0`；
  - `e_shoff` 指向节头表，`e_ehsize = 64`，`e_shentsize = 64`，`e_shnum` 为节数，`e_shstrndx` 为 `.shstrtab` 节索引。
- 节头为标准 `Elf64_Shdr`（64 字节），`sh_addr = 0`。
- 节顺序（建议固定，便于确定性测试与解析）：
  1. 索引 0：`SHT_NULL`；
  2. 数据段：每段一项，类型为 `SHT_PROGBITS`（rasm 只产生此类型）或解析器可接受的 `SHT_NOBITS`；`sh_flags = 0`；段内对齐需求初始为 0 并按 `.align` 取最大，输出时若仍为 0 则使用默认 16，否则使用该最大值；
  3. 有重定位的 `SHT_PROGBITS` 段对应的 `.rela<段名>`：`SHT_RELA`，`sh_link = .symtab 节索引`，`sh_info = 目标数据段索引`，`sh_entsize = 24`，`sh_addralign = 8`；`SHT_NOBITS` 段不生成重定位节；
  4. `.symtab`：`SHT_SYMTAB`，`sh_link = .strtab 索引`，`sh_info = 首个全局符号索引`，每项 24 字节；
  5. `.strtab`：`SHT_STRTAB`；
  6. `.shstrtab`：`SHT_STRTAB`。
- `SHT_PROGBITS` 段按各自对齐写入文件并补零；`SHT_NOBITS` 段不占文件字节（`sh_offset` 可记录当前文件游标，但不前进、不要求其内容落在文件范围内），其 `sh_size` 为内存大小。
- 只要求节头中的偏移/大小正确，链接器不依赖某一种固定排布，但 `rasm`/`ranlib` 输出采用统一布局以便测试。
- `.strtab`/`.shstrtab` 按 ELF 规范使用 NUL 结尾条目；仅文件格式内部如此，项目其它接口仍遵守 `ptr + len` 约定。

### 4.2 符号表

`Elf64_Sym` 字段（24 字节）：`st_name:u32`、`st_info:u8`、`st_other:u8`、`st_shndx:u16`、`st_value:u64`、`st_size:u64`。

- 第 0 项为全零空符号；所有 `STB_LOCAL` 符号排在全局符号前，`sh_info` 指向首个全局符号（无全局时为符号数）。
- 绑定只用 `STB_LOCAL (0)` / `STB_GLOBAL (1)`；类型首版统一 `STT_NOTYPE (0)`。
- 定义符号：
  - `st_shndx` = 所在数据段节索引（`SHT_PROGBITS` 或 `SHT_NOBITS`）；
  - `st_value` = 段内偏移（不是最终地址）；
  - `st_size` 在段内计算：到同段下一个已定义符号的偏移或到段末尾；同偏移别名中前一项长度为 0。
  - 绑定：`.export` 定义的符号为 `STB_GLOBAL`，其余为 `STB_LOCAL`。
- 未定义外部符号：`st_shndx = SHN_UNDEF (0)`，`st_value = 0`，`st_size = 0`，`STB_GLOBAL`（只写入被重定位引用的外部符号）。
- **写入 `.symtab` 的符号集合**：
  - 所有已定义符号（每个 `label:` 无论是否被引用都写入，局部符号同样写入，便于链接脚本 `keep` 按名字显式保留）；
  - 所有被重定位引用的未定义外部符号。
  - 不再有 `.reserve` 之类的“强制可见”指令或位标志。
- `st_other = 0`（不使用保留位/扩展位）；不生成段符号（`STT_SECTION`）。

### 4.3 重定位

`Elf64_Rela`（24 字节）：`r_offset:u64`（目标段内偏移）、`r_info:u64`（高 32 位符号索引，低 32 位类型）、`r_addend:i64`。

只使用以下标准 x86-64 重定位类型：

| rasm 修复类型 | ELF 类型 | 值 | 宽度 | 计算与范围 |
| --- | --- | --- | --- | --- |
| `FK_U8`/`FK_IMM8` | `R_X86_64_8` | 14 | 1 | `S + A`，要求 `0..0xff` |
| `FK_U16`/`FK_IMM16`/`FK_RET16` | `R_X86_64_16` | 12 | 2 | `S + A`，要求 `0..0xffff` |
| `FK_U32`/`FK_IMM32` | `R_X86_64_32` | 10 | 4 | `S + A`，要求 `0..0xffffffff` |
| `FK_U64`/`FK_IMM64` | `R_X86_64_64` | 1 | 8 | `S + A`，64 位写出 |
| `FK_DISP32` | `R_X86_64_32S` | 11 | 4 | `S + A`，要求有符号 32 位 |
| `FK_REL8` | `R_X86_64_PC8` | 15 | 1 | `S + A - P`，要求有符号 8 位 |
| `FK_REL16` | `R_X86_64_PC16` | 13 | 2 | `S + A - P`，要求有符号 16 位 |
| `FK_REL32` | `R_X86_64_PC32` | 2 | 4 | `S + A - P`，要求有符号 32 位 |

- `S` 为符号最终地址（输出段 VMA + 符号段内偏移）；`P` 为字段最终地址（所在输入段最终地址 + `r_offset`）。
- `FK_DISP8` 仍只用于常量位移，不产生重定位。
- 同一对象/同一段内重定位字段不得重叠；字段必须完全落在段内。
- 不输出 `R_X86_64_NONE`，也不使用 PLT/GOT 类型。

## 5. rld 链接流程

### 5.1 输入解析与校验

- 只接受 64 位小端 x86-64 `ET_REL`；校验 ELF 头、节头表范围、`shstrtab` 范围。
- 支持节类型：`SHT_NULL`、`SHT_PROGBITS`、`SHT_NOBITS`、`SHT_SYMTAB`、`SHT_STRTAB`、`SHT_RELA`。其它类型报错。
- 所有 `SHT_PROGBITS` / `SHT_NOBITS` 数据段都是可链接输入段；不解释/要求 `SHF_*` 标志（对象段 `sh_flags` 应为 0）。
- `SHT_NOBITS` 段没有文件内容：只使用 `sh_size` 和段内符号，不检查其内容落在文件范围内。
- 校验符号表/字符串表/重定位项范围、符号索引、段索引、符号绑定（只允许 LOCAL/GLOBAL）；校验段内符号范围不重叠（长度 0 允许同偏移别名）。`SHT_NOBITS` 段不要求符号范围对应实际字节内容，但仍校验 `st_value`/`st_size` 不超过 `sh_size`。
- `.symtab` 必须且只能有一个；重定位节通过 `sh_link` 指向符号表、`sh_info` 指向目标段；目标段必须是 `SHT_PROGBITS`（`SHT_NOBITS` 段不能带重定位）。

### 5.2 符号解析

- 引用解析规则：
  1. `STB_LOCAL` 符号：直接按当前对象内符号索引解析，要求已定义；不按名字跨对象查找，因此不同对象允许同名局部符号（这是相对旧 `ROBJ` 的变化）。
  2. `STB_GLOBAL` 且已定义：在所有对象的已定义全局符号中按名字查找；同名重复定义报错。
  3. `STB_GLOBAL` 且未定义：在所有对象的已定义全局符号中按名字查找；未找到或重复定义报错。
- 入口符号（`elf` 与 `raw` 均可写 `entry`）必须是已定义的全局符号，按名字解析；`elf` 将入口地址写入 `e_entry`；`raw` 没有 ELF 头，入口不写入产物、不产生强制效力，也不自动成为 GC 根。
- 链接脚本 `start_symbol`/`end_symbol` 定义的段边界符号作为“已定义全局绝对符号”参与按名字解析（供 `linux_startup` 引用 `__init_table_start`/`__init_table_end` 等）；与对象中已定义全局符号重名时报错；它们不属于任何对象/段，不参与 GC 标记。
- 丢弃/GC 掉的定义符号被引用时报错。

### 5.3 未使用符号剔除（GC，按输入段内符号区间）

保留旧 `ROBJ` 语义并按段隔离，不改为段级 GC：

- GC 单元是 `.symtab` 中所有已定义符号（局部与全局）在所属段内的区间 `[st_value, st_value + st_size)`，按段分别处理。
- 根（全部由链接脚本显式指定，没有默认根）：
  - 链接脚本 `keep` 匹配的符号（每个 `keep` 模式必须至少匹配一个符号，否则报错；可匹配任意已定义局部/全局符号）；
  - `elf` 模式的入口符号（入口本身必须由脚本 `entry` 显式指定，见 6.2）；
  - `raw` 模式没有入口根（`raw` 的 `entry` 无强制效力，不作为 GC 根），必须通过脚本 `keep` 显式指定根。
- 传播：
  - 已保留符号区间内的重定位目标符号标记为保留；
  - 不属于任何可见符号区间的段首未覆盖字节始终保留，其中的重定位目标同样作为根；
  - 同一输入段内，若下一个可见符号恰好紧接当前保留区间结尾，且当前区间末尾不是 `ret`（`0xC3`），则继续保留下一个块（`syscall` 不作为终止符）。跨段不再视为相邻。`SHT_NOBITS` 段的内容视为全零，末尾终止判断恒为否。
- 压缩：
  - 对每个输入段独立压紧，保留“未覆盖字节 + 已保留符号块”的原顺序；被丢弃块中的重定位忽略；
  - 更新段大小、符号 `st_value`、重定位 `r_offset` 与段内数据；`st_size` 不变；
  - `SHT_NOBITS` 段压紧只调整大小和符号/重定位偏移，不读写文件字节；
  - 段内没有任何可见符号时，整个输入段都是未覆盖字节，始终保留（与旧行为一致）。
- `ranlib` 不做 GC。

### 5.4 布局、文件输出与重定位回填

- 经 GC 后按显式提供的链接脚本把输入段匹配到输出段（无默认脚本、无默认布局）。
- 输出段属性（全部由链接脚本显式指定，无默认值；`size` 由内容推导）：
  - `size` = 按每个输入段 `sh_addralign` 对齐后的内容/内存大小之和，加上脚本 `trailer` 的字节数（`trailer` 紧跟最后一个输入段内容之后，不再做额外对齐）；
  - `type` = `SHT_PROGBITS` 或 `SHT_NOBITS`（脚本必须写 `type progbits|nobits`）；
  - `load` = 是否加载（脚本必须写 `load` 或 `noload`）；
  - `perm` = 读/写/执行权限（`load` 段必须写 `perm rwx`，位 `r/w/x`）；
  - `align` = `max(脚本 align（省略时为默认 16）, 该输出段匹配到的所有输入段 sh_addralign)`；脚本 `align` 若非零 2 的幂；若脚本**显式**给出的 `align` 小于任一匹配输入段的 `sh_addralign`，取最大值并打印 warning，不报错；省略 `align` 时使用默认 16 且同样取最大值（不告警）；没有匹配输入段时取脚本 `align` 或其默认值 16；
  - `mem_offset`：仅 `load` 段有意义，在最终内存布局中的相对偏移（按 `size` 累加，包含 NOBITS）；
  - `file_offset`：输出段在输出文件映像区的相对偏移（按文件内容长度累加）；NOBITS 在 ELF 中不占文件字节，在 raw 中按零字节展开。
- `trailer` 校验：仅 `type progbits` 输出段允许；`size` 为 1..8，`value` 必须可用 `size` 字节表示；若输出段有其他输入段，`trailer` 内容位于所有输入内容之后。
- `type nobits` 校验：
  - 匹配到的 `SHT_NOBITS` 输入段直接贡献大小；
  - 匹配到的 `SHT_PROGBITS` 输入段必须内容全为零字节（`res(n)`/对齐填充产生的零），否则报错；
  - `noload` 与 `type nobits` 组合报错；`type nobits` 与 `trailer` 组合报错；
  - 校验通过后输出段类型为 `SHT_NOBITS`，ELF 中不写文件内容，raw 中按 `size` 写零字节。
- 若输出段为 `SHT_PROGBITS` 且匹配到 `SHT_NOBITS` 输入段（来自已有 ELF 对象），该输入段按 `size` 以零字节物化到文件内容中。
- `noload` 输出段：
  - 两种输出模式都允许；在 `raw` 模式下单纯不输出到最终镜像（不占文件、不占内存地址）；
  - 不能是 `type nobits`，不写 `perm`，不能写 `vaddr`；
  - 必须排在所有 `load` 输出段之后；不参与 `mem_offset`/VMA/符号运行期地址计算，不进入任何 `PT_LOAD`；
  - `elf` 模式下文件内容按脚本顺序追加在可加载映像之后，`sh_addr = 0`，`sh_flags = 0`；`raw` 模式下不产生输出字节；
  - 不允许被重定位引用，也不允许自身携带重定位（报错）。
- 布局分两遍：
  1. 第一遍计算每个输出段的 `size`、类型、`load`/`perm` 与对齐；
  2. 第二遍先按脚本顺序处理全部 `load` 段，计算 `mem_offset`、`file_offset` 与 `vaddr`；再处理 `noload` 段：`elf` 模式按脚本顺序在加载映像之后分配 `file_offset`，`raw` 模式不分配输出偏移（`mem_offset` 均无定义/不可用）。
- 输出文件内的实际布局：
  - `raw`：文件偏移 0 起按输出段顺序连续写所有 `load` 段的内容与对齐填充；NOBITS 输出段按 `size` 写零字节；`noload` 段不输出。无 ELF 头、无节头、无 `PT_LOAD`；VMA 与文件布局无关，符号与重定位按 VMA 计算；不写入口、不设可执行权限。
  - `elf`：保留文件开头 `0x1000` 字节作为头部区，其中偏移 0 为 ELF 头，偏移 `0x40` 起为 `e_phnum` 个程序头（每项 56 字节），其余补零；要求 `0x40 + 56 × e_phnum ≤ 0x1000`。可加载映像从文件偏移 `0x1000` 开始，输出段的实际文件偏移为 `0x1000 + file_offset`（`noload` 段在可加载映像之后）。
- 回填重定位前先完成全部 VMA 计算；按第 4.3 节标准公式计算并做范围检查，写入输出缓冲中的对应文件字节（`SHT_NOBITS` 段不写内容）。

#### ELF 可执行文件的 `PT_LOAD` 生成

- 只有 `load` 输出段进入 `PT_LOAD`；`noload` 段不参与分段。
- 每个 `load` 段的程序头权限映射：`p_flags = (perm 含 r ? PF_R : 0) | (perm 含 w ? PF_W : 0) | (perm 含 x ? PF_X : 0)`。
- 按输出段顺序扫描 `load` 段，把连续输出段归入同一个 `PT_LOAD`：
  1. 当前输出段的 `perm` 与该 `PT_LOAD` 首段相同；
  2. 若当前输出段是 `SHT_PROGBITS`：必须满足 `vma - file_offset` 与该 `PT_LOAD` 首段相同（同一段内文件偏移到 VMA 的映射线性一致），且该 `PT_LOAD` 中还没有出现 NOBITS；不满足时开启新 `PT_LOAD`；
  3. 若当前输出段是 `SHT_NOBITS`：允许其 VMA 大于前一输出段末尾（对齐间隙由 `p_memsz > p_filesz` 的零页覆盖），可追加到当前 `PT_LOAD` 末尾；但一个 `PT_LOAD` 最多只能有一个 NOBITS 段且必须在末尾；若当前无 `PT_LOAD`、权限不同或 VMA 冲突则开启新的 NOBITS-only `PT_LOAD`；
  4. 遇到 NOBITS 后，后续 `load` 输出段必须开启新的 `PT_LOAD`；
  5. 由此，多个 `PT_LOAD` 在权限变化（`perm` 不同）、`vma - file_offset` 映射跳跃（非连续 VMA）或 NOBITS 后仍有后续加载段时产生。
- 每个 `PT_LOAD`：
  - `p_offset = 0x1000 + 首段 file_offset`，`p_vaddr = p_paddr = 首段 VMA`；
  - `p_filesz` = 该段中最后一个 `SHT_PROGBITS` 输出段的文件末尾（含段间对齐填充）减 `p_offset`；若该段只有 NOBITS，则 `p_filesz = 0`；
  - `p_memsz` = 该段最后一个输出段的末尾 VMA（`VMA + size`）减 `p_vaddr`（包含末尾 NOBITS 与对齐间隙）；
  - 校验 `p_filesz ≤ p_memsz`、段内各输出段 VMA 不重叠、文件字节不重叠；
  - 校验 `p_vaddr % 0x1000 == p_offset % 0x1000`（页对齐约束）；若首段对齐或前述间隙导致不满足，由布局在段前插入文件零填充以满足（填充不属于任何输出段）；`p_align = 0x1000`。
- 所有 `PT_LOAD` 均覆盖 `[p_offset, p_offset + p_filesz)` 的文件字节；`SHT_NOBITS` 不贡献文件字节，只扩大 `p_memsz`。

#### ELF 可执行文件的节头

- 在最后一个输出段内容之后写出 `.shstrtab`（`SHT_STRTAB`，`sh_flags = 0`），再写出节头表（8 字节对齐）；二者不包含在任何 `PT_LOAD` 的文件范围内。
- 节头表包含：
  - 索引 0：`SHT_NULL`；
  - 按输出段顺序的每个输出段：
    - `sh_type = SHT_PROGBITS/SHT_NOBITS`；
    - `sh_flags`：`load` 时为 `SHF_ALLOC | (perm 含 w ? SHF_WRITE : 0) | (perm 含 x ? SHF_EXECINSTR : 0)`；`noload` 时为 0；
    - `sh_addr = load ? VMA : 0`，`sh_offset = 0x1000 + file_offset`，`sh_size = size`，`sh_addralign = align`，`sh_link = 0`，`sh_info = 0`，`sh_entsize = 0`；
  - 最后一项：`.shstrtab`，`sh_addr = 0`，`sh_flags = 0`。
- ELF 头的 `e_phoff = 0x40`、`e_phnum = PT_LOAD 数量`、`e_phentsize = 56`；`e_shoff` 指向节头表，`e_shentsize = 64`，`e_shnum` 为节数，`e_shstrndx` 为 `.shstrtab` 索引。
- 可执行文件不写 `.symtab`/`.strtab`/`.rela`；`e_entry` 为入口符号最终地址；文件权限仍设为 `0755`。
- `p_memsz` 不再固定为旧实现的 `0x720000`，只覆盖实际输出段；依赖旧“大块 RWX 映射”的固定地址内存必须迁移为 NOBITS 输出段（见 7.3）。

### 5.5 ranlib（ET_REL 合并）

`rld ranlib <out> <obj>...` 输出一个合法的 ELF64 `ET_REL`，可直接再次作为 `rld elf/raw` 输入：

- **不接受链接脚本**：`rld ranlib` 禁止 `--script`；不做脚本匹配、`keep`/`discard`、布局（VMA/文件偏移）、属性指定或 GC，也不解析重定位。
- 按命令行输入对象顺序、对象内节顺序，把同名数据段的内容依次合并（数据段指 `SHT_PROGBITS`/`SHT_NOBITS`，不按 `SHF_*` 过滤）：
  - 同名输入段必须同为 `SHT_PROGBITS` 或同为 `SHT_NOBITS`，类型冲突报错；
  - 为保持每个输入段自身的 `sh_addralign`，每个输入段在合并输出段中的起点按其 `sh_addralign` 对齐；`SHT_PROGBITS` 段间的对齐填充写零，`SHT_NOBITS` 段间的对齐填充只增加大小；
  - 输出段 `sh_flags = 0`，`sh_addralign` 取最大值；
  - `SHT_NOBITS` 输入段只累加大小，不写文件字节；
  - 不做其他重排或内容变换。
- 合并符号表：
  - 复制所有输入符号（含未定义符号），重建字符串表；
  - 本地符号在前、全局符号在后；更新 `st_shndx`、`st_value`（加上输入段在输出段内的拼接偏移）、`st_size` 不变；
  - `st_other` 原样复制（按格式约定为 0）；
  - 不同输入对象出现同名**已定义全局**符号报错；局部符号可以同名（按索引区分，不再报错）；
  - 未定义全局符号可重复存在。
- 合并重定位：
  - 每个输入 `.rela<sec>` 的目标段映射到对应输出段，`r_offset` 加上拼接偏移，`r_info` 中符号索引重映射到新符号表，类型与加数与原来一致；
  - 按输出段汇总为新的 `.rela<outsec>`；`SHT_NOBITS` 输出段不生成重定位节。
- 输出仍是带完整节头、`.symtab`/`.strtab`/`.rela`/`.shstrtab` 的 ELF64 `ET_REL`；`sh_flags = 0`，NOBITS 输出段保持 `SHT_NOBITS` 类型。

## 6. rld 链接脚本 DSL

### 6.1 文件形式与命令行

- 链接脚本是行式文本：每行一条语句或一个闭合花括号；`#` 到行尾为注释；空行忽略；空白分隔 token。
- 命令行新增：

```sh
rld elf --script <file> <out> <obj>...
rld raw --script <file> <out> <obj>...
rld ranlib <out> <obj>...
```

- `rld elf`/`rld raw` **必须**提供 `--script <file>`；未提供时报错，不提供任何默认链接脚本。
- **没有 `--entry` 参数**：入口只由脚本的 `entry <symbol>` 指定；`rld` 不再接受 `--entry`，传入时按非法参数报错。
- `ranlib` 不接受链接脚本，指定 `--script` 时报错。
- 输入对象列表仍由命令行给出，链接脚本只描述布局，不包含输入文件列表（首版）。
- 入口的强制效力只对 `elf` 模式存在；`raw` 脚本允许写 `entry`（至多一条），但不写入产物、不作为 GC 根。

### 6.2 语法

```text
script      := statement*
statement   := "const" ident expr
             | "entry" ident
             | "keep" pattern+
             | "discard" pattern+
             | "output" ident "{" output_item* "}"
output_item := "input" pattern+
             | "optional"
             | "load" | "noload"
             | "perm" perm_chars
             | "type" ("progbits" | "nobits")
             | "align" expr
             | "vaddr" expr
             | "start_symbol" ident
             | "end_symbol" ident
             | "trailer" size value
perm_chars  ::= nonempty string made of 'r', 'w', 'x'
```

- 每条语句占一行；`output 名称 {` 的 `{` 位于行尾，闭合 `}` 单独一行。
- **每个输出段必须显式指定**：恰好一条 `load` 或 `noload`，恰好一条 `type progbits|nobits`；`load` 段还必须恰好一条 `perm` 与恰好一条 `vaddr`。`align` 可省略，默认 **16** 字节（显式给出时每个输出段最多一条）。没有默认 VMA/属性（对齐是唯一有默认值的属性）。
- `perm` 字符含义：`r` 可读、`w` 可写、`x` 可执行；可组合（如 `rwx`、`rx`、`r`、`rw`）。`noload` 段不得写 `perm`，且不能是 `type nobits`。
- `vaddr` 只允许用于 `load` 段且必须显式给出；`noload` 段不能写 `vaddr`。`align` 对两者均可写，省略时默认 16。
- `start_symbol <name>` / `end_symbol <name>` 只允许用于 `load` 段（每个输出段各最多一条）：在最终链接时定义名为 `<name>` 的全局绝对符号，值分别为该输出段起始 VMA 与 `VMA + size`。它们可供重定位引用（如 `init_table` 起止边界）；与对象中的已定义全局符号重名时报错；`ranlib` 不产生这类符号。
- `trailer <size> <value>`（每个输出段最多一条）：在输出段所有匹配输入段的内容之后追加 `<size>`（1..8）字节的小端常量 `<value>`；`<value>` 必须能由 `<size>` 字节表示。仅允许用于 `type progbits` 输出段；`trailer` 字节计入输出段 `size`、`mem_offset`/`file_offset`、`end_symbol` 及加载映像，不产生重定位。即使没有任何输入段匹配，只要写了 `trailer`，该输出段仍有内容，不视为空段。
- `optional`（每个输出段最多一条）：显式允许该输出段匹配不到任何输入段；此时若也没有 `trailer`，该输出段省略。未写 `optional` 的输出段匹配不到输入段且没有 `trailer` 时报错（不静默跳过）。
- `const` 按出现顺序求值，只能引用此前的常量与数字；无内置 `base` 变量。重复定义同名常量或引用未定义常量报错。
- `entry` 每个脚本至多一条；`elf` 脚本必须**恰好一条**，缺少或重复均报错（没有默认 `_start`，也没有命令行替代入口）。`raw` 脚本允许零条或一条 `entry`：按名字解析并校验其为已定义全局符号，但因 `raw` 无 ELF 头而**不产生强制效力**（不写入产物、不作为 GC 根），GC 根仍必须由 `keep` 显式指定。重复写 `entry` 在两种模式下均报错。
- `type`、`load`/`noload`、`perm`、`vaddr`、`align`、`start_symbol`、`end_symbol`、`trailer`、`optional` 每个输出段最多一条；同名输出段报错。
- 表达式（64 位无符号模运算）：
  - 十进制/十六进制数字、脚本 `const` 名、`file_offset`、`mem_offset`；
  - 支持 `+`、`-`、`*`、`/` 与圆括号；除零报错；
  - `mem_offset`、`file_offset` 只在 `load` 输出段的 `vaddr` 中有效：
    - `mem_offset` 是该输出段在加载内存布局中按对齐后的起始相对偏移（包含 NOBITS 的大小与对齐间隙）；
    - `file_offset` 是该输出段在输出映像区中的起始相对偏移（`raw` 为输出文件偏移；`elf` 为从可加载映像起点计算的偏移，实际文件偏移为 `0x1000 + file_offset`）。`elf` 中 NOBITS 不占文件字节，其 `file_offset` 等于当时文件游标但不前进。
- 通配规则（用于 `input`、`discard`、`keep`）：
  - 精确名称；
  - 或以 `*` 结尾的前缀匹配（如 `code.*`、`data.*`）；
  - 或单独的 `*` 匹配全部；
  - 不支持中间 `?`、多个 `*` 或字符类。
- `align` 可省略，默认 16 字节；显式给出时必须是正的 2 的幂。输出段有效对齐取 `max(脚本 align（省略时为 16）, 该输出段匹配到的所有输入段 sh_addralign)`；若脚本**显式**写出的 `align` 小于某些匹配输入段的 `sh_addralign`，链接器取最大值并在 stderr 打印 `rld: warning: output section alignment raised`，**不报错、不影响退出状态**；脚本未写 `align`（使用默认 16）而输入段对齐更大时不告警；没有匹配输入段时有效对齐 = 脚本 `align` 或默认 16。`noload` 块必须出现在所有 `load` 块之后；若 `load` 块出现在 `noload` 块之后报错。

### 6.3 匹配与布局语义

1. 先处理 `discard`：任何数据输入段（`SHT_PROGBITS`/`SHT_NOBITS`）只要匹配任一 `discard` 规则，就完全不参与后续匹配与链接；每个 `discard` pattern 必须至少匹配一个输入段，否则报错。
2. 按链接脚本中 `output` 块的出现顺序处理输出段；每个输出段内按 `input` 行顺序，逐条规则扫描：
   - 按命令行输入对象顺序；
   - 每个对象内按节头表顺序；
   - 取第一个匹配且尚未被先前规则认领的输入段。
3. 未被任何 `discard` 或 `input` 认领的数据输入段报错（明确要求脚本覆盖全部输入段，避免静默丢代码）。
4. 没有匹配到任何输入段且没有 `trailer` 的输出段：若写了 `optional` 则视为空段并省略；否则报错（不静默跳过）。有 `trailer` 的输出段即使无输入段也保留，其内容为 `trailer` 字节。
5. 输出段类型由脚本 `type` 指定，不从输入段继承：
   - `type nobits`：匹配的 `SHT_NOBITS` 输入段直接贡献大小；匹配的 `SHT_PROGBITS` 输入段必须全为零字节，否则报错；只能用于 `load` 段；
   - `type progbits`：匹配的 `SHT_NOBITS` 输入段按零字节物化。
6. 输出段内部按匹配到的输入段顺序拼接；每个输入段起点按其 `sh_addralign` 对齐：
   - `SHT_PROGBITS` 输出段/输入段间填充写零；
   - `SHT_NOBITS` 输出段/输入段间填充只增加段大小；
   - 若有脚本 `trailer <size> <value>`，在所有输入段内容之后按小端写入 `size` 字节 `value`。
7. 布局分两遍：
   - 第一遍计算每个输出段 `size`、类型、`load`/`perm` 与有效对齐（`max(脚本 align（默认 16）, 输入段 sh_addralign)`；脚本显式值偏小时打印 warning）；
   - 第二遍先处理所有 `load` 段（按脚本顺序），维护两个游标：`mem_cursor`（按段大小累加，包含 NOBITS）与 `file_cursor`（按文件内容长度累加）；
     - 输出段 `mem_offset = align_up(mem_cursor, align)`；
     - `SHT_PROGBITS` 输出段：`file_offset = align_up(file_cursor, align)`；随后 `mem_cursor`、`file_cursor` 均增加 `size`；
     - `SHT_NOBITS` 输出段：`elf` 模式 `file_offset = file_cursor` 且 `file_cursor` 不前进，`mem_cursor` 增加 `size`；`raw` 模式按零字节展开，`file_offset` 与游标推进方式与 PROGBITS 相同（`file_offset = mem_offset` 且两者均增加 `size`）；
     - 求值脚本显式给出的 `vaddr`（无默认 VMA）。
   - 然后处理所有 `noload` 段（必须有 `load` 段在前）：不使用 `mem_cursor`/`mem_offset`，不计算 VMA；`elf` 模式在加载映像之后分配 `file_offset`，`raw` 模式不分配输出偏移、不写入镜像。
8. 每个 `load` 段必须显式计算 `vaddr`；`noload` 段禁止 `vaddr` 与 `mem_offset`。脚本必须保证输出段 VMA 不重叠。
9. `raw` 模式允许 `vaddr` 任意（可跳跃、可前进也可回退，但输出段内存区间不得重叠）；文件仍按输出段顺序连续写出 `load` 段（NOBITS 写零），`noload` 段不输出。符号与重定位一律使用脚本给出的 VMA。
10. `elf` 模式也允许 `vaddr` 任意；`load` 输出段按 `perm`、`vma - file_offset` 映射与 NOBITS 位置自动划分 `PT_LOAD`（见 5.4），需满足页对齐约束 `p_vaddr % 0x1000 == p_offset % 0x1000`，且输出段内存区间与文件字节区间不得重叠。
11. `noload` 段不参与 `PT_LOAD`、VMA 计算与符号运行期地址；`elf` 模式下其文件内容排在所有 `load` 段之后并写入 ELF 文件，`raw` 模式下直接丢弃（不输出到最终镜像）。`noload` 输出段禁止参与任何重定位：既不允许 `load` 段的任何重定位以 `noload` 段内符号为目标（其 `S` 无运行期地址），也不允许匹配到 `noload` 输出段的任何输入段携带重定位（其段内没有可供 `P` 使用的地址）；发现任一种情况都报错。链入 `noload` 段的代码/数据因此必须是地址无关的纯内容（例如纯字符串、配置表等）。
12. `keep <pattern>` 作用于所有对象的已定义符号名（局部与全局均可匹配）；每个 `keep` pattern 必须至少匹配一个已定义符号，否则报错；匹配到的符号都是 GC 根。`elf` 的 `entry` 符号同样为 GC 根；`raw` 的 `entry` 无强制效力、不作为 GC 根。所有 GC 根都是显式指定的，没有默认根，也没有 `.reserve` 指令。

### 6.4 不提供默认链接脚本（全部显式）

- `rld elf`/`rld raw` 未给 `--script` 直接报错；没有默认布局、没有默认段名、没有默认属性、没有默认地址、没有默认入口、没有默认 GC 根。
- 纯汇编程序也必须自带链接脚本，并显式写每个输出块的 `load`/`noload`、`perm`（load）、`type`、`vaddr`（load）、输入匹配；`align` 可省略并使用默认 16（需要更大或明确值时显式写）；需要特殊能力时显式写 `optional`/`start_symbol`/`end_symbol`/`trailer`/`keep`/`discard`。
- `elf` 入口必须由脚本 `entry` 恰好指定一次（缺失/重复报错）；没有 `--entry` 命令行参数；`raw` 可写零或一条 `entry`（仅解析校验，无强制效力），GC 根通过 `keep` 显式给出。
- 地址不再有默认基址：脚本用 `const BASE 0x400000` 之类的常量 + 显式 `vaddr` 表达式指定每个加载段地址。
- 连最简单的单段程序也必须显式写脚本并显式在源文件开头 `.section code`：

```text
const BASE 0x400000
entry _start
output code {
    load
    perm rx
    type progbits
    align 0x1000
    vaddr BASE + mem_offset
    input code
}
```

- 多段程序需要为每个输入段/通配规则写对应输出块并明确全部属性；未匹配的输入段、未写 `optional` 且无匹配/无 trailer 的输出段都会报错。
- `raw` 模式同样需要脚本：脚本中的 `load` 输出块全部连续写入镜像（`type nobits` 按零字节展开），`noload` 输出块只参与匹配与校验、不输出到最终镜像。

### 6.5 非连续 VMA 示例（通用）

以下示例演示脚本中 VMA 与文件布局分离（段名与属性均为示例，不涉及 `metaverse` 重构）：

```text
const IMAGE_BASE 0x100000
const HIGH_DELTA 0xffff800000000000

output low {
    load
    perm rwx
    type progbits
    align 0x1000
    vaddr IMAGE_BASE + mem_offset
    input low
}

output high {
    load
    perm rwx
    type progbits
    align 0x1000
    vaddr HIGH_DELTA + IMAGE_BASE + file_offset
    input high
    input code
}
```

- `low` 显式写 VMA `IMAGE_BASE + mem_offset`（首个段时即 `0x100000`）；
- `high` 显式写 VMA 表达式 `HIGH_DELTA + IMAGE_BASE + file_offset`（raw 下 `file_offset == mem_offset`），实现非连续 VMA；
- 每个输出块都显式指定了 `load`/`perm`/`type`/`align`/`vaddr`；`raw` 输出不写程序头，`perm` 对最终镜像无运行时含义但脚本仍须提供完整属性；
- `raw` 模式下若脚本包含 `type nobits` 段，链接器在对应位置写零字节，保持连续物理镜像。

### 6.6 项目段命名规范与 ranlang `init_table`

#### 6.6.1 项目段命名规范

本项目的程序与链接脚本遵守以下段名约定（rasm/rld 自身不按名字推断属性，属性仍须在脚本中显式写）：

| 段名 | 含义 | 约定的链接属性 |
| --- | --- | --- |
| `code` | 可执行代码 | `load`、`perm rx`、`type progbits` |
| `data` | 可读写数据 | `load`、`perm rw`、`type progbits` |
| `rodata` | 只读数据 | `load`、`perm r`、`type progbits` |
| `reserve` | 预留空间段 | `load`、`perm rw`、`type nobits` |

- 不加载（`noload`）的段名自由设计，只要在链接脚本中标记 `noload` 并放在所有 `load` 段之后即可；不加载段不能参与重定位。
- `code`/`data`/`rodata`/`reserve` 是本项目约定，不是 ELF 通用约束；**不约束 `metaverse` 内核，也不修改/验证 `metaverse`**。
- 每个源文件必须显式写 `.section code`/`.section data`/`.section rodata`/`.section reserve` 等声明，没有默认段。
- 项目 ELF 程序的典型链接脚本（所有属性显式；`optional` 明确允许对应段缺失）：

```text
const BASE 0x400000
entry _start

output code {
    load
    perm rx
    type progbits
    align 0x1000
    vaddr BASE + mem_offset
    input code
    input code.*
}

output rodata {
    load
    perm r
    type progbits
    align 0x1000
    vaddr BASE + mem_offset
    optional
    input rodata
    input rodata.*
}

output data {
    load
    perm rw
    type progbits
    align 0x1000
    vaddr BASE + mem_offset
    optional
    input data
    input data.*
}

output reserve {
    load
    perm rw
    type nobits
    align 0x1000
    vaddr BASE + mem_offset
    optional
    input reserve
    input reserve.*
}
```

- `code` 为 RX `PT_LOAD`；`rodata` 为 R `PT_LOAD`；`data` 与末尾 `reserve` 合并为 RW `PT_LOAD`（`p_filesz` 到 `data` 末尾，`p_memsz` 延伸到 `reserve` 末尾）。如还有其他权限/映射，按 5.4 自动产生更多 `PT_LOAD`。
- `code`/`rodata`/`data`/`reserve` 源码必须显式切换对应段；迁移时需把可写全局数据从 `code` 移入 `data`/`reserve`、只读数据移入 `rodata`，并让链接脚本显式授予对应权限与地址。

#### 6.6.2 ranlang 可执行文件的 `init_table`

在以上命名基础上，ranlang 输出的可执行文件增加一个加载型的只读段 `init_table`：

- **内容**：一个 8 字节对齐的 64 位地址数组；每个非零项是 `code` 段中一个符号的最终地址，该符号对应的函数必须符合签名 `fn();`（无参数、无返回值）；数组最后一项是 0，表示结束。
- **编译器（ranc）侧**：
  - 为每个需要运行的全局初始化生成一个位于 `code` 输入段的函数符号（签名 `fn();`），生成的 rasm 代码必须显式写 `.section code`；
  - 在输入段 `init_table` 中按确定顺序（模块/声明顺序）输出 `.u64 <初始化函数符号>` 条目，由标准 `R_X86_64_64` 重定位回填最终地址；生成的 rasm 代码显式写 `.section init_table`；
  - 编译器输出的 `init_table` 输入段**不写结束 0**（便于多个 ranlang 对象合并/ranlib 合并）。
- **多个 obj 的拼接与结束项**：
  - 多个 obj 各自的输入段 `init_table` 由链接脚本的同一个输出块按输入对象顺序依次拼接；
  - 链接脚本使用 `trailer 8 0` 在所有输入条目之后追加唯一的 8 字节 0 结束项，因此无论有多少个 obj、`init_table` 是否有条目，最终输出数组都合法地以单个 0 结尾；
  - ranlang 可执行文件的链接脚本把 `init_table` 输出段写成（`BASE` 来自脚本显式 `const`；`vaddr`/`align` 均显式给出）：

```text
output init_table {
    load
    perm r
    type progbits
    align 0x1000
    vaddr BASE + mem_offset
    start_symbol __init_table_start
    end_symbol __init_table_end
    input init_table
    trailer 8 0
}
```
- 不同权限的 `PT_LOAD` 不能共享同一虚拟页（否则后映射会覆盖同页权限）；项目脚本把 `code`、`init_table`、`data`、`reserve` 等潜在不同权限的输出段对齐到 `0x1000`，同权限相邻段可用较小对齐共享 `PT_LOAD`。

  - `trailer` 位于所有匹配输入段之后，计入该输出段大小及 `__init_table_end`；没有 `init_table` 输入段时输出段仍只含结束 0。
  - `start_symbol`/`end_symbol` 让 `linux_startup` 通过 `.extern __init_table_start, __init_table_end` 获得段的起止 VMA；链接器按 6.2 规则定义这两个全局绝对符号。
  - `linux_startup` 在调用 `main` 之前按数组顺序遍历 `init_table`：读出 8 字节地址，若为 0 则停止；否则调用该地址（`fn();` 调用约定），然后前进 8 字节继续；完成后进入 `main`；启动代码同样显式写 `.section code`。
  - `init_table` 输出段为加载只读（`perm r`），可与 `rodata` 共享 R `PT_LOAD`；`data`/`reserve` 的初始化发生在其后（由全局初始化函数执行）。
- 不产生 `init_table` 的 ranlang 库/对象仍为合法输入；最终可执行文件的链接脚本必须包含上述 `init_table` 输出块（含 `trailer 8 0`）；`linux_startup` 不再提供结束项输入段。

### 6.7 扩展保留

后续如需再加，可按同一语法增加：

- `provide <name> <expr>`：定义带表达式的链接期绝对符号（当前已有 `start_symbol`/`end_symbol` 用于输出段边界）；
- `size(<output>)` / `end(<output>)` 表达式函数；
- `section` 级 GC / `gc` 开关；
- 显式 `segment`/程序头控制（覆盖自动分组，允许相同权限/映射强制分段或合并）；
- 更多 ELF 节类型、节标志（当前仅支持 `progbits`/`nobits` 与 `alloc/write/exec` 映射）；
- 可执行文件中的 `.symtab`/调试节输出。

首版不实现，避免 DSL 与 ELF 代码超出当前所需。

## 7. 源码与构建影响

### 7.1 rasm 模块改动方向

- `front/directives.rasm`：删除 `.address` 及分段记录；新增 `.section <name>`（只指定段名，无属性）；`.align` 改为当前段内对齐，段内对齐需求初始为 0 并更新为 `max(当前需求, .align 值)`，写对象时 0 回退为默认 16。
- `front/parser.rasm`：初始化段表但不预置任何默认当前段；第一趟要求先遇到显式 `.section` 才能输出字节/定义符号；符号定义记录段索引 + 段内偏移。
- `front/lexer.rasm` / `front/lookup.rasm` / `front/symbols.rasm` / `front/expr.rasm`：词法 DFA、token/表查找、符号与修复、表达式解析；符号表项增加段索引，修复记录增加“段索引 + 段内偏移”。
- `isa/encode.rasm` / `front/actions.rasm`：字节输出改为写入当前段缓冲；所有 `OUT_DESC` 偏移计算改为当前段偏移；`res(n)` 仍写零字节。
- `object/poly_expr.rasm` / `object/elf.rasm`：第二趟完成符号化表达式归约并生成 ELF 符号表、重定位表与节头；所有数据段均为 `SHT_PROGBITS`、`sh_flags = 0`，段内对齐需求初始为 0 并按 `.align` 取最大，输出时若仍为 0 则使用默认 16。
- `main.rasm`：入口、I/O 与流程调度，输出 ELF64 `ET_REL` 文件。
- `defs.rasmh`：共享缓冲区、结构、常量与 `alias` 定义。

### 7.2 rld 模块改动方向

- `defs.rasmh` / `util.rasm` / `model.rasm`：共享状态与结构、动态缓冲区/错误/匹配/对齐辅助、内部表访问器。
- `elf/object.rasm` / `elf/symbols.rasm`：解析并校验 ELF64 `ET_REL`；全局符号按名字解析、局部符号按索引解析、未定义引用重绑定。
- `script/expr.rasm` / `script/parse.rasm`：链接脚本词法/表达式求值、DSL 解析与校验。
- `link/match.rasm` / `link/gc.rasm` / `link/layout.rasm` / `link/resolve.rasm`：段匹配、符号 GC 与压紧、输出段布局、内容展开/重定位回填/`PT_LOAD` 分组。
- `output/raw.rasm` / `output/elf.rasm` / `output/ranlib.rasm`：`raw` 镜像、ELF 可执行文件（程序头/节头/`.shstrtab`）与 ranlib 合并。
- `main.rasm`：入口、命令行参数（含必选 `--script`）与 `elf`/`raw`/`ranlib` 流程调度；`io.rasm` 负责对象文件读取。

### 7.3 现有源码与测试迁移

- **`metaverse` 不在本次范围**：不修改 `metaverse/src/entry/entry.rasm`、不新增内核链接脚本、不改 `metaverse/Makefile`，也不保证其构建成功；其现有 `.address` 用法在移除后可能无法汇编，属于已知范围外影响。
- **所有可执行/raw 链接都要显式传入链接脚本**：`rld` 本身不提供默认脚本、默认段名、默认属性、默认地址、默认入口或默认 GC 根，`rasm`、`rld`、`rmake` 等工具及所有测试程序都必须提供链接脚本（如 `rasm.rld`、`rld.rld`），并在 Makefile/测试脚本中通过 `--script` 传入；`ranlang` 语言层另提供默认链接脚本 `ranlang/ranlang.rld`（安装为 `.install/ranlang.rld`），供 `ranc`、`texted` 与 ranlang 测试程序统一使用。每个输出块必须显式写 `load`/`noload`、`perm`（load）、`type`、`vaddr`（load）及输入匹配；`align` 省略时默认 16。`std.ranlib`/`libran.ranlib` 使用 `ranlib` 合并，不需要链接脚本。
- **项目段命名迁移**：按 6.6.1 约定，工具链项目程序把可执行代码放 `code`、可读写全局数据放 `data`、只读数据放 `rodata`、预留空间放 `reserve`；所有源文件必须在内容前显式写 `.section`，链接脚本为 `code`（`load`/`perm rx`/`progbits`）、`data`（`load`/`perm rw`/`progbits`）、`rodata`（`load`/`perm r`/`progbits`）、`reserve`（`load`/`perm rw`/`nobits`）写显式输出块。可写数据需从 `code` 迁入 `data`/`reserve` 以避免 RX 段写保护；不存在的可选段由脚本显式写 `optional`。
- **固定运行时内存的迁移**：旧工具依赖单 `PT_LOAD` 的固定 `p_memsz = 0x720000` 覆盖 `0x400000`–`0xb20000`，直接使用固定地址状态区（如 `rasm` 的 `0x610000` 区、`rld` 的 `0x40f000` 区）。改为按输出段映射 `PT_LOAD` 后，这些区域不再被自动映射；需要在这些工具的源文件中用 `.section reserve` + `res(n)` 声明大小，并在各自链接脚本中显式写 `load`、`perm rw`、`type nobits`、`vaddr`（`align` 默认 16 或显式指定）的输出段（并调整符号/地址使用），否则访问会落在未映射页或缺页。
- **ranlang 可执行文件与 `init_table`**：
  - `ranc` 生成的每个 rasm 源文件都显式写 `.section code`/`.section init_table` 等段声明；为全局初始化生成 `code` 段中的 `fn();` 函数符号，并在输入段 `init_table` 中按确定顺序输出 8 字节地址条目（`.u64` 符号，`R_X86_64_64` 重定位），不输出结束 0；
  - `ranlang/ranc/src/linux_startup.rasm` 显式写 `.section code`，在进入 `main` 前通过 `.extern __init_table_start, __init_table_end` 遍历调用 `init_table` 中的函数；不再由启动对象提供结束项输入段；
  - `ranlang` 提供语言级默认链接脚本 `ranlang/ranlang.rld`，构建到 `build/ranlang/ranlang.rld` 并安装为 `.install/ranlang.rld`；`ranc` 自身、`ranc` 生成程序、`texted` 与 ranlang 测试程序统一使用它。该默认脚本显式写 `output init_table`（`load`、`perm r`、`type progbits`、`align 0x1000`、`vaddr`、`start_symbol __init_table_start`、`end_symbol __init_table_end`、`input init_table`、`trailer 8 0`），并包含显式 `code`/`rodata`/`data`/`reserve` 输出块；多个 obj 的 `init_table` 输入段由同一输出块按输入顺序拼接，`trailer 8 0` 保证最终数组以唯一 0 结尾；
  - 无全局初始化的 ranlang 可执行文件最终 `init_table` 为单个 0；库对象可含 `init_table` 条目、不含结束 0。
- ELF 可执行文件改为在开头保留 `0x1000` 字节头部区、可加载映像从文件偏移 `0x1000` 开始，并按输出段权限/映射产生多个 `PT_LOAD` 与节头；依赖旧 `0x78` 镜像起点或旧 `0x400000` 固定映射范围的测试/布局假设都要更新。
- rasm 现有源码必须显式添加 `.section code`/`data`/`rodata`/`reserve` 等声明；任何未先 `.section` 就输出内容/定义符号的源码都报错。
- 现有测试：
  - 所有 `rld elf/raw` 测试调用都需提供测试链接脚本；缺少 `--script`、`elf` 缺少脚本 `entry`、传入已移除的 `--entry`、重复 `entry`、缺少 `vaddr`/`load`/`perm`/`type`、非法 `align` 均应报错；未写 `align` 使用默认 16；`raw` 写可选 `entry` 应被接受但不写入产物、不作为 GC 根（符号未保留时仍可被 GC 掉）；
  - rasm 测试增加未 `.section` 就定义标签/输出数据的报错用例，所有源码/fixture 显式补齐 `.section`；
  - `.address` 跳跃用例改为“多段 + 脚本 VMA 跳跃”用例；
  - 多项式重定位用例按新的表达式归约规则重写/删减；
  - `ranlib` 同名局部符号由“报错”改为“允许并正确重映射索引”；增加 `ranlib --script` 报错用例；
  - 增加脚本 `type nobits` 的 `elf` `p_memsz` / `raw` 零展开用例，以及 `type nobits` 输入非零报错用例；
  - 增加 `perm` 不同产生多个 `PT_LOAD`、VMA 跳跃产生多个 `PT_LOAD`、`noload` 段、节头表（按 `load`/`perm` 映射 `sh_flags`、`SHT_PROGBITS`/`SHT_NOBITS`）、`.shstrtab`、页对齐约束、缺少/非法属性、未匹配输入/输出错误、`optional`、`keep`/`discard` 无匹配报错、输入段对齐填充、`raw` 无默认 GC 根等用例；
  - 增加输出段脚本 `align` 小于输入段 `sh_addralign` 时取最大值并在 stderr 输出 warning、链接仍成功（退出码 0）的用例；
  - 增加 `start_symbol`/`end_symbol`、`trailer`（`size`/`value` 边界、无输入段仍有内容、与 `nobits` 冲突报错）、ranlang `init_table`（多个 obj 顺序拼接、多初始化函数顺序执行、空表单个 0、结束符最后、函数在 `code` 段）测试。
- 文档：
  - 删除/替换 `rld/OBJECT_FORMAT.md` 为 ELF64 子集规范（可命名 `rld/ELF_FORMAT.md`）；
  - 新增链接脚本说明（`rld/SCRIPT_FORMAT.md` 或 `rld/README.md` 章节）；
  - 更新 `rasm/README.md`、`rld/README.md`、根 `README.md`、`.ai/rules.md` 中所有 `ROBJ`/`.address`/ranlib 描述。

### 7.4 自举过渡

格式切换需要一次“成对升级”：

1. 第一阶段先用当前旧工具链构建新 `rasm`、新 `rld` 的可执行文件：新工具源码此时仍是无 `.section` 的旧语法（旧 rasm 可汇编、旧 rld 可链接），但新 rasm 代码已经实现对“无显式 `.section` 报错”的检查，新 rld 实现无默认脚本/默认属性/默认地址/默认入口的检查。
2. 不先安装其中一个，分别构建两个新产物后再同时安装 `.install/rasm` 与 `.install/rld`，形成“新 rasm 输出 ELF、新 rld 解析 ELF”的闭环；新链接脚本要求显式 `load`/`perm`/`type`/`vaddr` 及入口/根（`align` 默认 16，可显式覆盖）。
3. 给全部 `.rasm` 源码显式补齐 `.section`、链接脚本与属性（包括新 `rasm`/`rld` 自身源码和其链接脚本），再用新工具链重新汇编全部源码（对象为 ELF），重建标准库、`rld`、`rasm` 等，验证逐字节自举：新 `rasm` 汇编自身源码输出的 ELF 对象与新一轮对象一致，新 `rld` 能链接并生成可运行产物。
4. 最后更新项目工具/测试源码使用段命名规范、链接脚本与 `init_table`，并移除所有 `ROBJ` 相关代码、常量和文档；`metaverse` 不修改，也不纳入本轮构建验证。

