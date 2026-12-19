# texted

`texted` 是 ranlang 项目中的行列号文本编辑器，使用 rasm 语法编写，用于通过自身工具链手工维护与写回文本源码。
项目整体结构见 [`../README.md`](../README.md)，开发约束见 [`../.ai/rules.md`](../.ai/rules.md) 与 [`../AGENTS.md`](../AGENTS.md)。

行号与列号均从 1 开始并按字节计数。源码位于 `texted.rasm`，当前可执行文件为 `texted`。
文件内容缓冲区使用 `std.buf` 动态扩容，没有固定文件大小上限；文件读写、行处理、数值解析与文本裁剪使用 `std.io`、`std.text`、`std.parse` 标准库接口。

## 使用

运行 `./texted/texted` 后从标准输入接收命令：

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
./rasm/rasm std/src/io/file.rasm /tmp/std_io_file.obj
./rasm/rasm std/src/io/file_buf.rasm /tmp/std_io_file_buf.obj
./rasm/rasm std/src/io/stdio.rasm /tmp/std_io_stdio.obj
./rasm/rasm std/src/core/allocate.rasm /tmp/std_core_allocate.obj
./rasm/rasm std/src/mem/allocate.rasm /tmp/std_mem_allocate.obj
./rasm/rasm std/src/core/mem.rasm /tmp/std_core_mem.obj
./rasm/rasm std/src/core/buf.rasm /tmp/std_core_buf.obj
./rasm/rasm std/src/buf.rasm /tmp/std_buf.obj
./rasm/rasm std/src/core/parse.rasm /tmp/std_core_parse.obj
./rasm/rasm std/src/parse.rasm /tmp/std_parse.obj
./rasm/rasm std/src/core/text.rasm /tmp/std_core_text.obj
./rasm/rasm std/src/text.rasm /tmp/std_text.obj
./rasm/rasm --include-dir std/include texted/texted.rasm /tmp/texted.obj
./rld/rld elf /tmp/texted.new /tmp/texted.obj \
    /tmp/std_io_file.obj /tmp/std_io_file_buf.obj /tmp/std_io_stdio.obj \
    /tmp/std_core_allocate.obj /tmp/std_mem_allocate.obj /tmp/std_core_mem.obj \
    /tmp/std_core_buf.obj /tmp/std_buf.obj /tmp/std_core_parse.obj /tmp/std_parse.obj \
    /tmp/std_core_text.obj /tmp/std_text.obj
cmp /tmp/texted.new texted/texted
```
