# ran-project ELF64 `ET_REL` 目标文件格式

本文档描述 `rasm` 输出、`rld` 输入与 `rld ranlib` 输出的 ELF64 `ET_REL` 子集。旧 `ROBJ` 格式已完全移除。
该子集只覆盖本项目用到的部分：不包含动态链接、重定位压缩、段组、COMDAT、TLS、GOT/PLT、弱符号、
`SHN_COMMON`、`SHT_REL`、调试信息或归档文件（`.a`）。

## 1. ELF 头

文件为 64 位小端 x86-64 ELF，头部 64 字节：

- `e_ident`：`ELFCLASS64`、`ELFDATA2LSB`、版本 1、OSABI 0；
- `e_type = ET_REL (1)`，`e_machine = EM_X86_64 (62)`，`e_version = 1`；
- `e_entry = 0`，`e_phoff = 0`，`e_phnum = 0`，`e_phentsize = 0`；
- `e_shoff` 指向节头表，`e_ehsize = 64`，`e_shentsize = 64`，`e_shnum` 为节数，`e_shstrndx` 为
  `.shstrtab` 节索引。

## 2. 节头与文件布局

节头为标准 `Elf64_Shdr`（64 字节），`sh_addr = 0`。节顺序固定如下，便于确定性测试与解析：

1. 索引 0：`SHT_NULL`。
2. 数据段：每个命名段对应一项，`rasm` 只产生 `SHT_PROGBITS`；解析器也接受已有对象中的 `SHT_NOBITS`。
   `sh_flags = 0`；段内对齐需求初始为 0 并按 `.align` 取最大，输出时若仍为 0 则使用默认 `16`，否则使用该最大值。
3. 有重定位的 `SHT_PROGBITS` 数据段对应的 `.rela<段名>`：`SHT_RELA`，`sh_link` 为 `.symtab` 节索引，
   `sh_info` 为目标数据段索引，`sh_entsize = 24`，`sh_addralign = 8`。`SHT_NOBITS` 段不生成重定位节。
4. `.symtab`：`SHT_SYMTAB`，`sh_link` 为 `.strtab` 节索引，`sh_info` 为首个全局符号索引，每项 24 字节。
5. `.strtab`：`SHT_STRTAB`。
6. `.shstrtab`：`SHT_STRTAB`，包含各节名。

`SHT_PROGBITS` 段按各自对齐写入文件并补零。`SHT_NOBITS` 段不占文件字节：`sh_offset` 可记录当前文件
游标但不前进，也不要求其内容落在文件范围内；`sh_size` 表示内存大小。只要求节头中的偏移与大小正确，
链接器不依赖某一种固定排布，但 `rasm` 与 `ranlib` 输出采用统一布局。

`.strtab` 与 `.shstrtab` 按 ELF 规范使用 NUL 结尾条目；该约定仅限文件格式内部，项目其它接口仍遵守
`ptr + len` 约定。

## 3. 符号表

`Elf64_Sym` 每项 24 字节：`st_name:u32`、`st_info:u8`、`st_other:u8`、`st_shndx:u16`、`st_value:u64`、
`st_size:u64`。

- 第 0 项为全零空符号。所有 `STB_LOCAL` 符号排在全局符号之前，`sh_info` 指向首个全局符号索引（无全局
  符号时为符号数）。
- 绑定只使用 `STB_LOCAL (0)` 与 `STB_GLOBAL (1)`；类型统一 `STT_NOTYPE (0)`；`st_other = 0`；不生成
  段符号（`STT_SECTION`）。
- 已定义符号：`st_shndx` 为所在数据段节索引，`st_value` 为段内偏移（不是最终地址），`st_size` 为到同段
  下一个已定义符号的偏移或到段末尾；同偏移别名中前一项长度为 0。`.export` 定义的符号为 `STB_GLOBAL`，
  其余为 `STB_LOCAL`。
- 未定义外部符号：`st_shndx = SHN_UNDEF (0)`，`st_value = 0`，`st_size = 0`，`STB_GLOBAL`，且只写入被
  重定位引用的外部符号。
- 写入 `.symtab` 的符号集合为所有已定义符号（每个 `label:` 无论是否被引用，局部符号同样写入，便于链接
  脚本 `keep` 按名字保留）以及所有被重定位引用的未定义外部符号。没有 `.reserve` 之类的强制可见指令或
  位标志。
- 链接器校验同一数据段内已定义符号区间不重叠（长度 0 的同偏移别名允许），并校验 `st_value`/`st_size`
  不超过 `sh_size`；`SHT_NOBITS` 段同样校验范围，但不要求对应实际文件内容。

## 4. 重定位

`Elf64_Rela` 每项 24 字节：`r_offset:u64`（目标段内偏移）、`r_info:u64`（高 32 位符号索引，低 32 位
类型）、`r_addend:i64`。只使用以下标准 x86-64 重定位类型：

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
- 同一对象、同一段内重定位字段不得重叠，且字段必须完全落在段内。
- 不输出 `R_X86_64_NONE`，也不使用 PLT/GOT 重定位类型。

## 5. `rasm` 输出映射

- 源文件由 `.section <name>` 声明与切换命名段，没有默认段；每个非空命名段成为一个 `SHT_PROGBITS` 节。
  空段（无字节且无符号）不写入对象文件。段名没有特殊语义，`rasm` 不携带或推断最终段的加载性、权限、
  `progbits`/`nobits` 或 VMA。
- 对象数据段 `sh_flags = 0`，`sh_addralign = max(16, .align 最大值)`。`SHT_NOBITS` 只由链接脚本在最终
  链接时指定，不由 `rasm` 产生。
- `label:` 记录 `(当前段, 段内偏移)`；符号 `st_value` 为段内偏移，最终地址由链接器按输出段 VMA 计算。
- 符号化表达式在第二趟归约为常量或单个 `S + A` / `S + A - P` 重定位：若所有段基址系数为 0，则表达式是
  常量（例如同段符号差）；否则必须恰好一个不同段或未定义符号组的总系数为 1，其余为 0。系数不为 1、
  多个不同符号同时具有非零净系数、符号乘除等不可归约形式报错。
- 相对重定位的加数约定：`call rel32` 含 `-4`，short 分支含 `-1`，16 位相对含 `-2`，RIP 相对含 `-(4 + k)`。
- `.extern` 声明只用于汇编期校验，不写入导入表；被重定位引用的未定义外部符号写入 `.symtab`。

## 6. `rld` 解析与 `ranlib` 输出

- 链接器只接受上述 64 位小端 x86-64 `ET_REL` 子集，校验 ELF 头、节头表、`shstrtab`、字符串表、符号表、
  重定位项范围、符号索引、段索引与符号绑定；未知节类型报错。
- 重定位节必须通过 `sh_link` 指向唯一 `.symtab`，通过 `sh_info` 指向 `SHT_PROGBITS` 目标段；`SHT_NOBITS`
  段不能携带重定位节。
- `rld ranlib` 合并输出同样是本文档定义的 ELF64 `ET_REL`：同名数据段按输入顺序拼接并保持各自类型的
  `SHT_PROGBITS`/`SHT_NOBITS`，输出段 `sh_flags = 0`，`sh_addralign` 取最大值；符号与重定位被复制、
  重映射到新符号表并加上拼接偏移；`SHT_NOBITS` 输出段不生成重定位节。合并规则详见 [`README.md`](README.md)。
