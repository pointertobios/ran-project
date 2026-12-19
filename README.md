# ranlang

ranlang 是一个从零开始的自举式 x86-64 工具链项目：不依赖外部汇编器、链接器、编译器或脚本工具，
从手写 ELF64 二进制出发，逐步使用自身工具链构建汇编器、文本编辑器与操作系统内核。
项目源码、二进制与验证过程均只使用仓库自身产物完成。

## 目录结构

- `rasm/`：x86-64 汇编器 `rasm`，详见 [`rasm/README.md`](rasm/README.md)
- `texted/`：行列号文本编辑器 `texted`，详见 [`texted/README.md`](texted/README.md)
- `metaverse/`：操作系统内核 `metaverse`，详见 [`metaverse/README.md`](metaverse/README.md)
- `rld/`：目标文件链接器 `rld` 与 `ROBJ` 目标文件格式，详见 [`rld/README.md`](rld/README.md) 与
  [`rld/OBJECT_FORMAT.md`](rld/OBJECT_FORMAT.md)
- `.ai/rules.md`、`AGENTS.md`：开发硬约束、工作流程与汇编代码风格

## 开发流程

主流程为：修改 `rasm/src/rasm.rasm` → 用当前 `rasm/rasm` 汇编出 ROBJ 目标文件 →
用 `rld raw` 链接出新版 `rasm/rasm` → 用新支持替换 `rasm/src/rasm.rasm` 与
`texted/texted.rasm` 中的原始字节/旧写法 → 重新汇编并验证对象与链接产物逐字节一致。

自举与构建产物一致性验证：

```sh
./rasm/rasm rasm/src/rasm.rasm /tmp/rasm.obj && ./rld/rld raw /tmp/rasm.new /tmp/rasm.obj && cmp /tmp/rasm.new rasm/rasm
./rasm/rasm texted/texted.rasm /tmp/texted.obj && ./rld/rld raw /tmp/texted.new /tmp/texted.obj && cmp /tmp/texted.new texted/texted
./rasm/rasm rld/src/rld.rasm /tmp/rld.obj && ./rld/rld raw /tmp/rld.new /tmp/rld.obj && cmp /tmp/rld.new rld/rld
```

详细开发规则见 [`.ai/rules.md`](.ai/rules.md) 与 [`AGENTS.md`](AGENTS.md)。

## 开发约定

- 仅使用仓库自身工具链与产物：不使用外部汇编器、链接器、反汇编器、编译器、objcopy/objdump 或脚本工具生成/修改源码。
- 文本源码修改通过 `texted/texted` 手工完成；`rasm` 只负责汇编源文件，不改写源文件。
- 每次为 `rasm` 增加指令或语法支持并汇编出新版后，立即用新支持替换 `rasm/src/rasm.rasm` 与
  `texted/texted.rasm` 中对应的原始字节/旧写法，再重新汇编两者并验证逐字节一致与自举保持。
- 汇编源码统一 4 空格缩进：标签、注释与 `alias` 顶格，指令与 `.uXX` 数据行缩进 4 空格；
  函数/顶层标签之间及段注释前后空行分隔，局部标签保持紧凑；指令注释只补充说明，不重复指令本身。

## 下一步

- 继续扩展工具链并推进 `metaverse` 内核开发。
- 保持各子项目源码与可执行文件逐字节对应及自举不动点。