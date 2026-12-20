# rld

`rld` 是 ran-project 项目中的轻量链接器，使用 rasm 语法编写，将 `ROBJ` 目标文件按命令行顺序链接为
ELF64 可执行文件、原始二进制镜像，或合并为新的 `ROBJ` 库文件。目标文件格式规范见
[`OBJECT_FORMAT.md`](OBJECT_FORMAT.md)。
项目整体结构见 [`../README.md`](../README.md)，开发约束见 [`../.ai/rules.md`](../.ai/rules.md) 与
[`../AGENTS.md`](../AGENTS.md)。

## 使用

```sh
./.install/rld <elf|raw|ranlib> [--entry <sym>] <out> <obj>...
```

- 第一个参数为输出格式：`elf` 生成单 `PT_LOAD` 的 ELF64 可执行文件，`raw` 生成不带头的原始镜像，
  `ranlib` 将输入对象按顺序合并为一个新的 `ROBJ` 文件。
- `--entry <sym>` 用于指定 ELF64 入口符号，默认使用 `_start`；仅 `elf` 模式可用，且入口符号
  在所有对象的 `GLOBAL` 导出符号中解析。
- 输出路径之后的参数为按链接顺序排列的 `ROBJ` 目标文件。
- 对象内的符号与重定位字段保存镜像区偏移，按地址映射分段表映射为对象相对地址；链接时按参数顺序拼接各对象镜像并回填重定位。
- 输出基址由模式决定：`elf` 固定使用 `0x400000`，`raw`/`ranlib` 使用 `0`。
- ELF64 的 `p_filesz` 为输出文件大小，`p_memsz` 固定为 `0x720000`，映射 `0x400000`–`0xb20000` 的工作区。
- 对象镜像之间不插入对齐填充；`raw` 模式下后一对象的地址从上个对象的末尾地址顺延。
- 仅链接到 `elf` 时要求地址映射无跳跃（所有分段 bias 为 0）；`raw`/`ranlib` 支持并保留地址跳跃。
- 符号先在当前对象导出表中解析，再解析其他对象的 `GLOBAL` 导出符号；同一对象内重复导出名与
  跨对象重复全局符号定义均报错；`ranlib` 合并后的对象内符号名必须唯一，因此跨对象同名符号
  （含本地符号）也会报错。
- 对象文件不保存 `.extern` 声明或导入表；`.extern` 由 `rasm` 在汇编期校验，`rld` 仍按重定位目标符号名解析外部符号，未命中时报错。
- 校验导出符号镜像偏移与长度范围、同对象内符号镜像范围不重叠、地址映射分段表以及变长重定位项
  （多项式符号名列表、类型、字段越界、同一对象内字段偏移重叠）；镜像按顺序直接拼接并检查累计长度溢出。
- 输出 `elf`/`raw` 时按符号 `size` 剔除未被使用的符号区间：`elf` 从入口符号出发，`raw` 从位于
  镜像起点偏移 0 的符号出发，带 `PRESERVE` 标志的导出符号始终作为根；沿重定位与同一对象内的
  连续块（`ret`/`syscall` 除外）递归标记保留符号，再压紧镜像并重写导出符号值、重定位偏移、地址映射分段偏移与入口地址。
  `ranlib` 只合并不剔除，并保持导出符号 `flags`（含 `PRESERVE`）不变。
- 可达性只保证重定位引用、根符号与同对象相邻导出符号的顺序落入；跨对象顺序落入、被未覆盖字节
  隔开的顺序落入、`ret`/`syscall` 后的顺序落入以及运行时计算得到的地址（间接跳转/调用、跳转表
  算术目标等）不保证保留；终止判断仅检查块尾字节 `0xC3` / `0F 05`，详见 [`OBJECT_FORMAT.md`](OBJECT_FORMAT.md)。
- 错误时向 stderr 输出 `rld: error` 并退出 1；参数不足或模式非法时输出 usage 并退出 1。

## 模块划分

- `src/rld.rasm`：入口、命令行参数解析与链接流程编排
- `src/defs.rasmh`：动态缓冲区描述符、运行时状态、对象表字段、ROBJ 常量与重定位类型
- `src/io.rasm`：基于 `std.io.file` 的对象文件读取封装
- `src/util.rasm`：范围检查与变长重定位项步进
- `src/object.rasm`：ROBJ 文件头、镜像区、导出表、变长重定位表与地址映射分段表解析校验
- `src/symbols.rasm`：符号重名检查、符号解析、入口解析与未使用符号标记
- `src/reloc.rasm`：重定位项宽度、多项式求值、范围/重叠检查与回填
- `src/layout.rasm`：按保留符号压缩镜像并重写导出符号值、重定位偏移与地址映射分段偏移
- `src/ranlib.rasm`：合并多个对象并输出新的 ROBJ
- `src/elf.rasm`：ELF64 文件头与程序头写出

内存管理：对象文件内容、对象路径表、对象表、输出缓冲与 GC 队列均使用 `std.mem.allocate` / `std.buf` 动态增长，不再受固定地址区域、对象数量或输出大小上限约束。

## 构建

标准库先按 [`../std/README.md`](../std/README.md) 构建并安装为 `.install/std.ranlib`。各模块由 `.install/rasm` 汇编为 ROBJ 对象到 `build/rld/src/`，再由 `.install/rld elf` 直接链接 `.install/std.ranlib` 生成 `build/rld/rld`，比较后复制安装：

```sh
mkdir -p build/rld/src
./.install/rasm --include-dir std/include rld/src/rld.rasm build/rld/src/rld.obj
./.install/rasm --include-dir std/include rld/src/io.rasm build/rld/src/io.obj
./.install/rasm --include-dir std/include rld/src/util.rasm build/rld/src/util.obj
./.install/rasm --include-dir std/include rld/src/object.rasm build/rld/src/object.obj
./.install/rasm --include-dir std/include rld/src/symbols.rasm build/rld/src/symbols.obj
./.install/rasm --include-dir std/include rld/src/reloc.rasm build/rld/src/reloc.obj
./.install/rasm --include-dir std/include rld/src/layout.rasm build/rld/src/layout.obj
./.install/rasm --include-dir std/include rld/src/ranlib.rasm build/rld/src/ranlib.obj
./.install/rasm --include-dir std/include rld/src/elf.rasm build/rld/src/elf.obj
./.install/rld elf build/rld/rld build/rld/src/rld.obj build/rld/src/io.obj build/rld/src/util.obj \
    build/rld/src/object.obj build/rld/src/symbols.obj build/rld/src/reloc.obj build/rld/src/layout.obj \
    build/rld/src/ranlib.obj build/rld/src/elf.obj .install/std.ranlib
chmod +x build/rld/rld
cmp build/rld/rld .install/rld
cp build/rld/rld .install/rld
```

## 测试

```sh
./rld/tests/run.sh
```

测试源码位于 `tests/`：

- `obj_*.rasm`：真实 `rasm` 源码模块，直接由 `rasm` 汇编为 ROBJ 后供 `rld` 链接测试：
  - `obj_a.rasm`、`obj_b.rasm`：跨对象 `R_PC32` 重定位、入口与 ELF 执行验证
  - `obj_reloc.rasm`：全部重定位类型与本地符号解析
  - `obj_default_entry.rasm`：默认入口 `_start`
  - `obj_elf_abs.rasm`：ELF 基址 `0x400000` 下的绝对重定位执行验证
  - `obj_entry.rasm`：自定义入口符号 `--entry my_entry` 验证
  - `obj_gc_main.rasm`、`obj_gc_lib.rasm`：未使用符号剔除及 `ranlib` 合并后的压缩链接验证（`dead_local` 自引用以保留在对象中）
  - `obj_unref.rasm`：未引用局部标签不写入导出表后其字节仍随前一块保留
  - `obj_preserve.rasm`：`.reserve` 符号作为 GC 根保留、未被保留的不可达导出符号被剔除
  - `obj_jump.rasm`：`.address` 地址跳跃；`raw`/`ranlib` 支持并重映射分段，`elf` 拒绝非零分段 bias
  - `obj_poly.rasm`：多符号一次多项式重定位（常量加数、符号系数、括号与减法）
  - `neg_sym_mul.rasm`、`neg_sym_div.rasm`：非线性符号表达式应报错
  - `neg_extern_const.rasm`：未定义的 `.extern` 符号参与常量求值应报错
  - `neg_reserve_undef.rasm`：`.reserve` 符号未定义应报错
- `expected_*_raw.rasm`：raw 期望镜像字面量，经 `rasm` 汇编后再由 `rld raw` 提取镜像用于逐字节比较
- `ranlib` 测试：把多个对象合并为库文件后再用 `elf`/`raw` 链接，验证合并对象可直接作为输入，
  并检查重名符号、`--entry` 限制等错误路径
- `raw_*.rasm`：非法 ROBJ 字面量生成源，经 `rasm` 汇编后再由 `rld raw` 提取出目标对象，用于验证：
  - `raw_bad_addr.rasm`：导出符号镜像偏移超出镜像范围
  - `raw_bad_len.rasm`：导出符号长度超出镜像范围
  - `raw_dup_sym.rasm`：同对象重复导出符号
  - `raw_overlap.rasm`：重定位字段偏移重叠
  - `raw_overlap_sym.rasm`：同对象符号镜像范围重叠
