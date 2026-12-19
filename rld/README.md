# rld

`rld` 是 ranlang 项目中的轻量链接器，使用 rasm 语法编写，将 `ROBJ` 目标文件按命令行顺序链接为
ELF64 可执行文件或原始二进制镜像。目标文件格式规范见 [`OBJECT_FORMAT.md`](OBJECT_FORMAT.md)。
项目整体结构见 [`../README.md`](../README.md)，开发约束见 [`../.ai/rules.md`](../.ai/rules.md) 与
[`../AGENTS.md`](../AGENTS.md)。

## 使用

```sh
./.install/rld <elf|raw> [--entry <sym>] <out> <obj>...
```

- 第一个参数为输出格式：`elf` 生成单 `PT_LOAD` 的 ELF64 可执行文件，`raw` 生成不带头的原始镜像。
- `--entry <sym>` 用于指定 ELF64 入口符号，默认使用 `_start`；仅 `elf` 模式可用，且入口符号
  在所有对象的 `GLOBAL` 导出符号中解析。
- 输出路径之后的参数为按链接顺序排列的 `ROBJ` 目标文件。
- 对象内所有地址均只是镜像区相对偏移；链接时按参数顺序直接拼接各对象镜像并回填重定位。
- 输出基址由模式决定：`elf` 固定使用 `0x400000`，`raw` 使用 `0`。
- ELF64 的 `p_filesz` 为输出文件大小，`p_memsz` 固定为 `0x720000`，映射 `0x400000`–`0xb20000` 的工作区。
- 对象镜像之间不插入对齐填充；`raw` 模式下后一对象的地址从上个对象的末尾地址顺延。
- 链接到 `elf` 时禁止 `.address` 导致的地址跳跃，导出符号值必须落在本对象镜像范围内。
- 符号先在当前对象导出表中解析，再解析其他对象的 `GLOBAL` 导出符号；同一对象内重复导出名与
  跨对象重复全局符号定义均报错。
- 对象文件不保存 `.extern` 声明或导入表；`.extern` 由 `rasm` 在汇编期校验，`rld` 仍按重定位目标符号名解析外部符号，未命中时报错。
- 校验导出符号值、符号长度范围及同对象内符号地址范围不重叠；检查重定位类型、字段越界以及
  同一对象内重定位字段地址重叠；镜像按顺序直接拼接并检查累计长度溢出与缓冲区上限。
- 错误时向 stderr 输出 `rld: error` 并退出 1；参数不足或模式非法时输出 usage 并退出 1。

## 模块划分

- `src/rld.rasm`：入口、命令行参数解析与链接流程编排
- `src/defs.rasmh`：内存布局、对象表字段、ROBJ 常量与重定位类型
- `src/io.rasm`：基于 `std.io.file` 的对象文件读取封装
- `src/util.rasm`：范围检查
- `src/object.rasm`：ROBJ 文件头、镜像区与导出表解析校验
- `src/symbols.rasm`：符号重名检查、符号解析与入口解析
- `src/reloc.rasm`：重定位宽度、范围/重叠检查与回填
- `src/layout.rasm`：输出布局计算与镜像拷贝
- `src/elf.rasm`：ELF64 文件头与程序头写出

## 构建

各模块及依赖的 `std` 模块分别由 `.install/rasm` 汇编为 ROBJ 对象到 `build/` 下对应原程序目录结构，再由 `.install/rld elf` 按下列顺序链接为 `build/rld/rld`，比较后复制安装：

```sh
mkdir -p build/rld/src build/std/src/core build/std/src/io build/std/src/mem
./.install/rasm --include-dir std/include rld/src/rld.rasm build/rld/src/rld.obj
./.install/rasm --include-dir std/include rld/src/io.rasm build/rld/src/io.obj
./.install/rasm --include-dir std/include rld/src/util.rasm build/rld/src/util.obj
./.install/rasm --include-dir std/include rld/src/object.rasm build/rld/src/object.obj
./.install/rasm --include-dir std/include rld/src/symbols.rasm build/rld/src/symbols.obj
./.install/rasm --include-dir std/include rld/src/reloc.rasm build/rld/src/reloc.obj
./.install/rasm --include-dir std/include rld/src/layout.rasm build/rld/src/layout.obj
./.install/rasm --include-dir std/include rld/src/elf.rasm build/rld/src/elf.obj
./.install/rasm --include-dir std/include std/src/io/file.rasm build/std/src/io/file.obj
./.install/rasm std/src/io/stdio.rasm build/std/src/io/stdio.obj
./.install/rasm std/src/process.rasm build/std/src/process.obj
./.install/rasm std/src/core/mem.rasm build/std/src/core/mem.obj
./.install/rasm std/src/mem/copy.rasm build/std/src/mem/copy.obj
./.install/rasm std/src/core/text.rasm build/std/src/core/text.obj
./.install/rasm std/src/text.rasm build/std/src/text.obj
./.install/rld elf build/rld/rld build/rld/src/rld.obj build/rld/src/io.obj build/rld/src/util.obj \
    build/rld/src/object.obj build/rld/src/symbols.obj build/rld/src/reloc.obj build/rld/src/layout.obj \
    build/rld/src/elf.obj build/std/src/io/file.obj build/std/src/io/stdio.obj build/std/src/process.obj \
    build/std/src/core/mem.obj build/std/src/mem/copy.obj build/std/src/core/text.obj build/std/src/text.obj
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
- `expected_*_raw.rasm`：raw 期望镜像字面量，经 `rasm` 汇编后再由 `rld raw` 提取镜像用于逐字节比较
- `raw_*.rasm`：非法 ROBJ 字面量生成源，经 `rasm` 汇编后再由 `rld raw` 提取出目标对象，用于验证：
  - `raw_bad_addr.rasm`：导出符号值超出镜像范围（地址跳跃拒绝）
  - `raw_bad_len.rasm`：导出符号长度超出镜像范围
  - `raw_dup_sym.rasm`：同对象重复导出符号
  - `raw_overlap.rasm`：重定位字段地址重叠
  - `raw_overlap_sym.rasm`：同对象符号地址范围重叠
