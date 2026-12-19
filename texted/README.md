# texted

`texted` 是 ranlang 项目中的行列号文本编辑器，使用 rasm 语法编写，用于通过自身工具链手工维护与写回文本源码。
项目整体结构见 [`../README.md`](../README.md)，开发约束见 [`../.ai/rules.md`](../.ai/rules.md) 与 [`../AGENTS.md`](../AGENTS.md)。

行号与列号均从 1 开始并按字节计数。源码位于 `texted.rasm`，当前可执行文件为 `texted`。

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
./rasm/rasm --include-dir std/include texted/texted.rasm /tmp/texted.obj
./rld/rld elf /tmp/texted.new /tmp/texted.obj /tmp/std_io_file.obj
cmp /tmp/texted.new texted/texted
```
