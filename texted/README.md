# texted

`texted` 是 ran-project 项目中的行列号文本编辑器，使用 rasm 语法编写，用于通过自身工具链手工维护与写回文本源码。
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

标准库先按 [`../std/README.md`](../std/README.md) 构建并安装为 `.install/std.ranlib`。

```sh
mkdir -p build/texted
./.install/rasm --include-dir std/include texted/texted.rasm build/texted/texted.obj
./.install/rld elf build/texted/texted build/texted/texted.obj .install/std.ranlib
chmod +x build/texted/texted
if [ -f .install/texted ]; then cmp build/texted/texted .install/texted; fi
cp build/texted/texted .install/texted
```
