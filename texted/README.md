# texted

`texted` 是 ran-project 的行列号文本编辑器，用于通过自身工具链手工维护与写回文本源码。当前实现完全使用
ranlang 编写，不再保留汇编实现；标准库符号通过 `extern fn` 声明在 `std.ran` 中导入（`std.buf`、
`std.io`、`std.parse`、`std.text` 等）。项目整体结构见 [`../README.md`](../README.md)，开发约束见
[`../.ai/rules.md`](../.ai/rules.md) 与 [`../AGENTS.md`](../AGENTS.md)。

## 模块结构

- `std.ran`：`Buf` 布局与标准库 `extern` 声明。
- `editor.ran`：`Editor` 状态（用元组与类型别名表示）及编辑、文件、显示操作。
- `commands.ran`：命令解析与 `handle_line`。
- `texted.ran`：模块声明、主循环与入口。

## 基本约定

- 行号与列号均从 1 开始，按字节计数。
- 源码按模块拆分，当前可执行文件为 `.install/texted`。
- 文件内容缓冲区使用 `std.buf` 动态扩容，没有固定文件大小上限。
- 输入行缓冲、数字格式化缓冲与文档缓冲区通过 `std.mem`（及 `std.buf`）分配并释放，不使用固定内存地址。
- 文件读写、行处理、数值解析与文本裁剪通过 `extern` 声明直接调用 `std.io`、`std.text`、`std.parse` 标准库符号，源码使用模块级 `use` 简化导入。
- 构建时由 `ranc` 把 `texted.ran` 及其模块编译为 `build/texted/texted.rasm`，再由 `rasm` 汇编为
  `build/texted/texted.obj`，最后使用 ranlang 提供的默认链接脚本 `build/ranlang/ranlang.rld`（安装为
  `.install/ranlang.rld`），与 `build/ranlang/ranc/src/linux_startup.obj` 及 `build/std/std.ranlib` 一起
  由 `rld elf --script <script>` 链接成 `build/texted/texted`，`install` 目标复制为 `.install/texted`。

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
