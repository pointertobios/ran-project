# ranlang 自举记录

目标：不依赖任何外部工具链，从手写二进制开始，自举出汇编器、再自举出高级语言。

本文件记录目前的进度与下一步，不做整体规划。

## 目录

```
00-hello-world/   手写 ELF64 hello world（文档 + 二进制）
01-hex-writer/    手写交互式十六进制写入/加载工具（文档 + 二进制）
02-rasm/          手写汇编器 rasm（汇编源码 rasm.rasm + 二进制 rasm）
rasm              上一版 rasm 可执行文件（1811 字节，尚不支持符号语法）
rasm-next         用上一版 rasm 汇编 rasm.rasm 得到的下一版 rasm（2148 字节，支持符号语法）
rasm-next-new     用 rasm-next 再次汇编 rasm.rasm 的结果（与 rasm-next 逐字节相同）
```

## 已完成

### 步骤 0：手写 ELF64 x86-64 hello world

- 文件：`00-hello-world/hello-world.hex.txt`、`00-hello-world/hello-world`
- 内容：纯手工编写的 170 字节 ELF64 可执行文件（x86-64 指令集，Linux 系统调用），
  用 `write` 输出 `Hello, World!` 后 `exit(0)`。
- 已验证：可正常输出并返回退出码 0。

### 步骤 1：hex-writer

- 文件：`01-hex-writer/hex-writer.hex.txt`、`01-hex-writer/hex-writer`
- 内容：直接按 x86-64 指令编码手工写出的 2098 字节 ELF64 程序（Linux 系统调用，无 libc，
  除字节数据外全用 64 位寄存器），交互式十六进制写入工具：
  - 提示当前 4 位小写十六进制地址 + ": "，读取空格分隔的 2 位小写十六进制字节
  - 数据行非法（1 位十六进制 / 非法字符等）整行作废，地址不递增
  - `#a <hex>`、`#a +/-<hex>`、`#w <path>`、`#l <path>`、`#s` 命令
  - 向高地址跳转时中间区域补 0；`#s` 每行输出 8 个字节
- 已验证：覆盖写入/作废/绝对与相对地址/补零/文件写出/文件加载/非法命令提示等场景。
- 用途：手工录入二进制；已用它写出 `02-rasm/rasm`。

### 步骤 2：rasm（汇编器第一版）

- 文件：`02-rasm/rasm.rasm`（对应的汇编源码）、`02-rasm/rasm`（二进制）、
  `rasm`（上一版）、`rasm-next` / `rasm-next-new`（新版自举产物）。
  原 `rasm.hex.txt` 文本描述已删除。
- 内容：直接按 x86-64 指令编码手工写出的 2148 字节 ELF64 程序（Linux 系统调用，无 libc，
  除字节数据外全用 64 位寄存器）。当前语言支持：
  - `.u8` / `.u16` / `.u32` / `.u64` 原始数据定义：逗号分隔、`0x` 开头、带完整前导 0 的
    指定位宽小写十六进制（2/4/8/16 位），按小端序输出
  - 程序符号（symbol）语法：合法符号字符为数字、大小写字母、`_`、`.`，首字符不能是数字；
    一行中从第一个非空格开始到 `:` 之前都是符号内容；`:` 后可跟数据指令、注释，也可以不写
  - `//` 单行注释
  - 用法：`./rasm <in.rasm> <out.bin>`；语法/IO 错误向 stderr 打印 `rasm: error` 并退出 1；
    参数不足打印 usage 并退出 1
- rasm 暂不具备链接 / 生成 ELF 头的功能，因此 `rasm.rasm` 用 `.u8` 原始数据依次给出
  **整个 ELF 文件**（ELF 头 + Program header + 机器码 + 只读数据）。
- 注意：当前 `rasm.rasm` 里的标签仍是 `// ...` 注释，不含真正的符号语法——因为用来汇编它的
  上一版 rasm 还不认识符号语法（自举时源文件只能用旧 rasm 支持的语法）。
- 已验证：功能/错误用例（含符号语法各类合法/非法情形）通过。
- 自举链验证（按手工步骤执行）：
  1. `./rasm` 为上一版（1811 字节，不含符号语法）；`./rasm 02-rasm/rasm.rasm rasm-next`
     得到 `rasm-next`（2148 字节，支持符号语法）。
  2. 用 `rasm-next` 汇编同一份 `02-rasm/rasm.rasm` 得到 `rasm-next-new`。
  3. `rasm-next` 与 `rasm-next-new` 逐字节对比完全一致，且均与 `02-rasm/rasm` 一致。
  说明含符号语法的新版 rasm 已到达自举不动点：能生成与自身完全相同的二进制。
- 当前状态：根目录 `./rasm` 已退回上一版（1811 字节）；新版（2148 字节，含符号语法）
  以 `rasm-next` / `rasm-next-new` / `02-rasm/rasm` 的形式存在。

## 下一步

1. 继续扩展 rasm 语法（指令编码等，具体方案开始时再补充）。
2. 文件内容的修改/生成都由 hex-writer 完成（包括改写 `rasm.rasm`）；rasm 只负责把源文件
   汇编成二进制，不改写源文件。
