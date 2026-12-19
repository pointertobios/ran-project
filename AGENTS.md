# ranlang 开发规则

- 每次修改 rasm、增加新的指令/语法支持并汇编出新的 `rasm` 后，必须立即用新支持把
  `02-rasm/rasm.rasm` 和 `texted/texted.rasm` 中对应的原始字节或旧写法替换为汇编语句。
- 替换后必须用新 `rasm` 重新汇编两者，确认输出逐字节一致并验证自举（新 `rasm` 汇编自身源码输出与自身逐字节一致）。
- 修改文本源码优先通过 `texted/texted` 完成；详细进度见 `README.md` 与 `.ai/rules.md`。
- 汇编语句的注释不要重复指令本身，只保留补充说明。
