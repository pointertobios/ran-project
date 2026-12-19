# texted

`texted` 是 ranlang 项目中的行列号文本编辑器，使用 rasm 语法编写，用于通过自身工具链手工维护与写回文本源码。
项目整体结构见 [`../README.md`](../README.md)，开发约束见 [`../.ai/rules.md`](../.ai/rules.md) 与 [`../AGENTS.md`](../AGENTS.md)。

行号与列号均从 1 开始并按字节计数。源码位于 `texted.rasm`，当前可执行文件为 `.install/texted`。
文件内容缓冲区使用 `std.buf` 动态扩容，没有固定文件大小上限；文件读写、行处理、数值解析与文本裁剪使用 `std.io`、`std.text`、`std.parse` 标准库接口。

## 使用

运行 `./.install/texted` 后从标准输入接收命令：

- `#i <line> <text>`：在 `<line>` 前插入新行（`line` 可为行数 + 1）
- `#a <line> <col> <text>`：在指定行列位置插入文本
- `#d <line> <col> <count>`：删除同一行内从 `col` 开始的 `count` 个字符
- `#x <line>`：删除整行
- `#s`：显示所有行
- `#l <path>`：载入文件
- `#w <path>`：写出文件
- `#h`：帮助；`#q`：退出

## 构建

```sh
mkdir -p build/std/src/core build/std/src/io build/std/src/mem build/texted
./.install/rasm std/src/io/file.rasm build/std/src/io/file.obj
./.install/rasm std/src/io/file_buf.rasm build/std/src/io/file_buf.obj
./.install/rasm std/src/io/stdio.rasm build/std/src/io/stdio.obj
./.install/rasm std/src/core/allocate.rasm build/std/src/core/allocate.obj
./.install/rasm std/src/mem/allocate.rasm build/std/src/mem/allocate.obj
./.install/rasm std/src/core/mem.rasm build/std/src/core/mem.obj
./.install/rasm std/src/core/buf.rasm build/std/src/core/buf.obj
./.install/rasm std/src/buf.rasm build/std/src/buf.obj
./.install/rasm std/src/core/parse.rasm build/std/src/core/parse.obj
./.install/rasm std/src/parse.rasm build/std/src/parse.obj
./.install/rasm std/src/core/text.rasm build/std/src/core/text.obj
./.install/rasm std/src/text.rasm build/std/src/text.obj
./.install/rasm std/src/process.rasm build/std/src/process.obj
./.install/rasm --include-dir std/include texted/texted.rasm build/texted/texted.obj
./.install/rld elf build/texted/texted build/texted/texted.obj \
    build/std/src/io/file.obj build/std/src/io/file_buf.obj build/std/src/io/stdio.obj \
    build/std/src/core/allocate.obj build/std/src/mem/allocate.obj build/std/src/core/mem.obj \
    build/std/src/core/buf.obj build/std/src/buf.obj build/std/src/core/parse.obj build/std/src/parse.obj \
    build/std/src/core/text.obj build/std/src/text.obj build/std/src/process.obj
chmod +x build/texted/texted
if [ -f .install/texted ]; then cmp build/texted/texted .install/texted; fi
cp build/texted/texted .install/texted
```
