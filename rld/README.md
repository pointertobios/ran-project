# rld

`rld` 是 ran-project 的链接器，使用 rasm 编写，将 ELF64 `ET_REL` 子集目标文件链接为 ELF64 可执行文件或
原始二进制镜像，或用 `ranlib` 按输入顺序把多个 `ET_REL` 对象合并为一个新的 `ET_REL` 对象。对象格式见
[`OBJECT_FORMAT.md`](OBJECT_FORMAT.md)。
项目整体结构见 [`../README.md`](../README.md)，开发约束见 [`../.ai/rules.md`](../.ai/rules.md) 与
[`../AGENTS.md`](../AGENTS.md)。

## 使用

```sh
./.install/rld elf --script <file> <out> <obj>...
./.install/rld raw --script <file> <out> <obj>...
./.install/rld ranlib <out> <obj>...
```

- `elf` / `raw` 必须显式提供 `--script <file>`；没有默认链接脚本、默认段名、默认段属性、默认地址、默认入口
  或默认 GC 根。
- 没有 `--entry` 选项；入口只能在脚本中用 `entry <symbol>` 指定。`elf` 必须恰好指定一条 `entry`，`raw` 可写
  零条或一条（仅按名字校验，不写入产物，也不作为 GC 根）。传入 `--entry` 按非法参数报错。
- `ranlib` 不接受链接脚本或其他选项；对 `ranlib` 传入 `--script` 报错。
- 失败时向 stderr 输出 `rld: error` 并退出 1。

## 输入对象

- 只接受 64 位小端 x86-64 ELF64 `ET_REL`；支持节类型 `SHT_NULL`、`SHT_PROGBITS`、`SHT_NOBITS`、
  `SHT_SYMTAB`、`SHT_STRTAB`、`SHT_RELA`，其它类型报错。`SHT_NOBITS` 段没有文件内容，只使用 `sh_size`
  与段内符号。
- 所有 `SHT_PROGBITS` / `SHT_NOBITS` 数据段都是可链接输入段，不依据 `SHF_*` 过滤；`SHT_NOBITS` 段不能
  携带重定位节，`.symtab` 必须且只能有一个。
- `STB_LOCAL` 符号直接按当前对象内符号索引解析，因此不同对象允许同名局部符号；`STB_GLOBAL` 已定义与
  未定义引用都在所有对象的已定义全局符号中按名字查找，同名重复定义报错。
- 入口与脚本 `start_symbol`/`end_symbol` 都按名字解析为已定义全局符号；脚本边界符号作为全局绝对符号
  参与解析，与对象中的已定义全局符号重名时报错。被 `discard` 或 GC 剔除的定义符号若被引用报错。

## 输出模式

### `raw`

- 按脚本顺序连续写出所有 `load` 输出段：`SHT_PROGBITS` 写内容与零填充，`SHT_NOBITS` 按 `size` 展开为零
  字节；`noload` 段不输出。
- 不写 ELF 头、程序头、节头或入口地址，也不设置可执行权限；VMA 与文件偏移分离，符号与重定位一律按脚本
  `vaddr` 计算。
- `raw` 的 `entry` 无强制效力；GC 根必须通过脚本 `keep` 显式指定。

### `elf`

- 文件开头保留 `0x1000` 字节头部区：偏移 0 为 ELF64 头，偏移 `0x40` 起为 `e_phnum` 个程序头（每项 56
  字节），其余补零；可加载映像从文件偏移 `0x1000` 开始，输出段实际文件偏移为 `0x1000 + file_offset`。
- 仅 `load` 输出段进入 `PT_LOAD`；`perm` 映射为 `p_flags`（`r`/`w`/`x` 对应 `PF_R`/`PF_W`/`PF_X`），
  `p_align = 0x1000`。按输出段顺序自动分组：`perm` 相同、`SHT_PROGBITS` 的 `vma - file_offset` 相同且
  尚未出现 NOBITS 的连续段可归入同一 `PT_LOAD`；`SHT_NOBITS` 只能位于 `PT_LOAD` 末尾且每个 `PT_LOAD`
  至多一个；权限变化、VMA 映射跳跃或 NOBITS 之后仍有加载段时开启新 `PT_LOAD`。
- 校验输出段 VMA 区间与文件字节区间不重叠、`p_filesz <= p_memsz`、`p_vaddr % 0x1000 == p_offset % 0x1000`；
  若首段对齐或段间间隙导致页对齐不满足，在输出段前插入文件零填充（不属于任何输出段）。
- 不同权限的 `PT_LOAD` 不应共享同一虚拟页：Linux 按页映射，后映射的段会覆盖同页权限；请用足够大的
  输出段 `align`（如 `0x1000`）让不同权限的加载段落在不同页。
- `SHT_NOBITS` 输出段不占 ELF 文件字节，只扩大 `p_memsz`。
- 在最后一个输出段之后写出 `.shstrtab`（`SHT_STRTAB`）与节头表；节头包含 `SHT_NULL`、按输出段顺序的每个
  输出段以及 `.shstrtab`。`load` 段的 `sh_flags` 含 `SHF_ALLOC` 并按 `perm` 加 `SHF_WRITE`/`SHF_EXECINSTR`，
  `sh_addr` 为 VMA；`noload` 段 `sh_flags = 0`、`sh_addr = 0`。可执行文件不写 `.symtab`/`.strtab`/`.rela`。
- `e_entry` 为脚本 `entry` 符号的最终地址；输出文件权限设为 `0755`。`noload` 段内容排在可加载映像之后并
  写入 ELF 文件。

### `SHT_NOBITS` 与 `noload`

- 输出段是否为 NOBITS 只由脚本 `type nobits` 指定；`rasm` 只产生 `SHT_PROGBITS`。`type nobits` 必须
  `load`，不能与 `trailer` 组合；匹配到的 `SHT_NOBITS` 输入段直接贡献大小，匹配到的 `SHT_PROGBITS`
  输入段必须内容全为零字节，否则报错。
- 若 `type progbits` 输出段匹配到 `SHT_NOBITS` 输入段，该输入段按零字节物化到文件内容。
- `noload` 输出段在两种模式都允许：`raw` 模式不输出；`elf` 模式追加在加载映像之后。`noload` 不能是
  `type nobits`，不能写 `perm` 或 `vaddr`，必须排在所有 `load` 输出段之后；不允许被重定位引用，也不允许
  自身携带重定位。

## 链接脚本 DSL

链接脚本是行式文本：每行一条语句或一个闭合花括号，`#` 到行尾为注释，空行忽略，空白分隔 token。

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
```

- 每个 `output` 块必须显式写恰好一条 `load`/`noload` 与一条 `type`；`load` 块还必须写恰好一条 `perm`
  （非空 `r`/`w`/`x` 组合）与恰好一条 `vaddr`，`noload` 禁止 `perm` 与 `vaddr`。`align` 可省略，默认
  `16`；显式值必须是正的 2 的幂。
- 输出段有效对齐为 `max(脚本 align（省略时为 16）, 匹配输入段的 sh_addralign)`。若脚本**显式**写出的
  `align` 小于某些匹配输入段的 `sh_addralign`，链接器取最大值并向 stderr 打印
  `rld: warning: output section alignment raised`，不报错、退出码仍为 0；省略 `align` 而取最大值时不告警。
- `entry` 每个脚本至多一条：`elf` 必须恰好一条，缺失或重复报错；`raw` 可零条或一条。
- `keep` 匹配已定义符号名（局部与全局均可）作为 GC 根；`discard` 排除匹配的数据输入段。每个 pattern 必须
  至少匹配一个符号或输入段，否则报错。通配只支持精确名称、以 `*` 结尾的前缀匹配和单独的 `*`。
- `input` 按输出块出现顺序、块内规则顺序、命令行对象顺序、对象内节头顺序认领尚未匹配的输入段；未被
  `discard` 或 `input` 认领的数据输入段报错。没有匹配输入段且没有 `trailer` 的输出块必须写 `optional`，
  否则报错；写了 `optional` 时该空段省略。
- `trailer <size> <value>`（每块至多一条）在所有输入段内容之后追加 `size`（1..8）字节小端 `value`；仅允许
  `type progbits`，即使没有输入段匹配也保留该输出段内容。
- `start_symbol`/`end_symbol` 每个输出块各至多一条，仅允许用于 `load` 段：定义输出段起始 VMA 与
  `VMA + size` 的全局绝对符号，供重定位引用（例如 `init_table` 起止边界）；`ranlib` 不产生这类符号。
- `const` 按出现顺序求值，只能引用此前常量与数字，无内置 `base`；重复定义或引用未定义常量报错。
- 表达式为 64 位无符号模运算，支持十进制/十六进制数、`const` 名、`file_offset`、`mem_offset`、`+ - * /`
  与圆括号，除零报错。`mem_offset`/`file_offset` 只在 `load` 输出段的 `vaddr` 中有效。
- 布局分两遍：先按脚本顺序处理全部 `load` 段，再处理 `noload` 段。`raw` 与 `elf` 都允许 `vaddr` 任意
  跳跃，但输出段内存区间不得重叠；`elf` 还要求输出段文件字节区间不重叠并满足页对齐约束。

### 示例：最小单段程序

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

### 示例：项目段命名与 ranlang `init_table`

本项目程序约定段名：`code`（可执行代码，`load`/`perm rx`/`progbits`）、`data`（可读写数据，`load`/`perm rw`/
`progbits`）、`rodata`（只读数据，`load`/`perm r`/`progbits`）、`reserve`（预留空间，`load`/`perm rw`/
`nobits`）；这些属性仍必须在链接脚本中显式写出，不加载段名自由设计。ranlang 可执行文件的链接脚本还包含
只读 `init_table` 输出块，用 `trailer 8 0` 在多个对象的条目之后追加唯一的 8 字节 0 结束项：

```text
output init_table {
    load
    perm r
    type progbits
    align 8
    vaddr BASE + mem_offset
    start_symbol __init_table_start
    end_symbol __init_table_end
    input init_table
    trailer 8 0
}
```

## 未使用符号剔除（GC）

`elf`/`raw` 在匹配前对每个输入段按已定义符号区间 `[st_value, st_value + st_size)` 做 GC 并压紧；`ranlib`
不做 GC。GC 单元是局部与全局已定义符号的区间，按段分别处理。

- 根全部由脚本显式指定：`keep` 匹配的符号；`elf` 模式还包含入口符号（`raw` 的入口不作根）。
- 保留区间内重定位的目标符号继续保留；不属于任何可见符号区间的段首字节始终保留；同一输入段内紧接保留
  区间结尾的下一个符号，若上一区间末尾不是 `ret`（`0xC3`），也继续保留。跨段不视为相邻；
  `syscall` 不作为终止符，避免丢弃紧接其后的同函数代码；`SHT_NOBITS` 段末尾终止判断恒为否。
- 压紧后更新段大小、符号 `st_value` 与重定位 `r_offset`，`st_size` 不变；`SHT_NOBITS` 只调整大小与偏移，
  不读写文件字节。段内没有任何可见符号时整个输入段保留。

## ranlib 合并

`rld ranlib <out> <obj>...` 不读链接脚本，不做匹配、布局、GC 或重定位解析，只按命令行输入对象顺序与对象
内节顺序合并同名数据段（`SHT_PROGBITS`/`SHT_NOBITS`）：

- 同名输入段必须同为 `SHT_PROGBITS` 或同为 `SHT_NOBITS`，类型冲突报错。每个输入段按自身
  `sh_addralign` 对齐后拼接：`SHT_PROGBITS` 段间填充写零，`SHT_NOBITS` 段间填充只增加大小。输出段
  `sh_flags = 0`、`sh_addralign` 取最大值；`SHT_NOBITS` 输入段只累加大小，不写文件字节。
- 复制所有输入符号（含未定义符号）并重建字符串表；局部符号在前、全局符号在后，更新 `st_shndx`、
  `st_value`（加上输入段在输出段内的拼接偏移），`st_size` 与 `st_other` 不变。不同对象的同名已定义全局符号
  报错；同名局部符号按索引区分、允许存在；未定义全局符号可重复。
- 每个输入 `.rela` 的目标段映射到对应输出段，`r_offset` 加上拼接偏移，`r_info` 中的符号索引重映射到新
  符号表，类型与加数不变；按输出段汇总为新的 `.rela<outsec>`；`SHT_NOBITS` 输出段不生成重定位节。
- 输出是带完整节头与 `.symtab`/`.strtab`/`.rela`/`.shstrtab` 的合法 ELF64 `ET_REL`，可直接再次作为
  `rld elf` 或 `rld raw` 的输入。

## 模块划分

- `src/main.rasm`：程序入口、命令行解析与 `elf`/`raw`/`ranlib` 流程调度。
- `src/io.rasm`：基于 `std.io.file` 的对象文件读取封装。
- `src/defs.rasmh`、`src/util.rasm`：共享结构/状态定义、动态缓冲区、错误输出、通配匹配与对齐辅助。
- `src/model.rasm`：对象表、输入段表、符号表、输出段表与匹配记录访问器。
- `src/elf/object.rasm`：ELF64 `ET_REL` 对象解析（节头、符号表、重定位节与输入段登记）。
- `src/elf/symbols.rasm`：全局符号查找与未定义引用重绑定。
- `src/script/expr.rasm`：链接脚本表达式求值与词法扫描辅助。
- `src/script/parse.rasm`：链接脚本解析与校验。
- `src/link/match.rasm`：`discard` 排除与输入段到输出段的匹配。
- `src/link/gc.rasm`：未使用符号剔除与段压紧。
- `src/link/layout.rasm`：输出段大小、对齐、偏移、VMA、重叠检查与符号地址计算。
- `src/link/resolve.rasm`：段内容展开、重定位回填与 `PT_LOAD` 分组。
- `src/output/raw.rasm`：`raw` 镜像输出。
- `src/output/elf.rasm`：ELF64 可执行文件头、程序头、节头与映像输出。
- `src/output/ranlib.rasm`：`ranlib` 同名段、符号表与重定位合并。
- ELF 对象头校验与头/节/程序头/符号/重定位记录写入、字符串表追加通过 `elf-ran` 库（生成的 `build/elf-ran/include/elf/elf.rasmh` 与 `libelf_ran.ranlib`）复用；ELF 对象解析与输出布局逻辑保留在 `rld/src/elf/` 与 `rld/src/output/`。
