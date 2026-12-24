# texted

`texted` 是 ran-project 的行列号文本编辑器，使用 rasm 语法编写，用于通过自身工具链手工维护与写回文本
源码。项目整体结构见 [`../README.md`](../README.md)，开发约束见 [`../.ai/rules.md`](../.ai/rules.md)
与 [`../AGENTS.md`](../AGENTS.md)。

## 基本约定

- 行号与列号均从 1 开始，按字节计数。
- 源码位于 `texted.rasm`，当前可执行文件为 `.install/texted`。
- 文件内容缓冲区使用 `std.buf` 动态扩容，没有固定文件大小上限。
- 文件读写、行处理、数值解析与文本裁剪使用 `std.io`、`std.text`、`std.parse` 标准库接口。

## 使用

运行 `./.install/texted`，从标准输入接收命令：

| 命令 | 作用 |
| --- | --- |
| `#i <line> <text>` | 在 `<line>` 前插入新行（`line` 可为行数 + 1） |
| `#a <line> <col> <text>` | 在指定行列位置插入文本 |
| `#d <line> <col> <count>` | 删除同一行内从 `col` 开始的 `count` 个字符 |
| `#x <line>` | 删除整行 |
| `#s` | 显示所有行 |
| `#l <path>` | 载入文件 |
| `#w <path>` | 写出文件 |
| `#h` / `#q` | 显示帮助 / 退出 |
