# libran

`libran` 是 `ranlang` 语言项目的编译器前端库，负责词法分析、token tree 构建、RST 语法分析、语义分析
（类型系统、作用域、模块路径、表达式类型检查与 AST 构建）以及节点存储。它不处理命令行、错误诊断的格式化与
输出、RST/AST 打印；
这些职责属于编译器入口 [`../ranc/`](../ranc/README.md)。

项目整体结构见 [`../../README.md`](../../README.md)，开发约束见
[`../../.ai/rules.md`](../../.ai/rules.md) 与 [`../../AGENTS.md`](../../AGENTS.md)。

## 构建产物

- 构建产物：`build/ranlang/libran/libran.ranlib`
- 安装产物：`.install/libran.ranlib`
- 使用方式：`ranc` 链接该归档与标准库。

```sh
./.install/rmake ranlang
./.install/rmake ranlang install
./.install/rmake ranlang test
```

## 对外接口

共享头文件 `src/defs.rasmh` 暴露运行期状态、token/token tree/AST 布局与错误状态地址。

| 入口 | 作用 | 返回值 |
| --- | --- | --- |
| `lex_source(ptr, len)` | 词法分析，结果写入 `TOK_BUF` | 成功 `0`，失败 `-1` |
| `lex_source_append(ptr, len, file_id)` | 向 `TOK_BUF` 追加文件模块 token | 起始 token 与结束 token 数 |
| `build_token_tree()` | 按 `{}`、`[]`、`()` 构建 token tree，根写入 `TT_ROOT` | 成功 `0`，失败 `-1` |
| `build_token_tree_append(start, end)` | 为追加的模块 token 构建新 token tree | 新根 tt 索引 |
| `parse_program(root_tt)` | 解析原始语法树（RST），文件模块在解析中按 `name.ran` 递归加载 | 成功返回 RST 根节点索引，失败 `-1` |
| `analyze_program(rst_root)` | 模块准备（解析模块树、`use`、可见性并展平）、语义分析与表达式类型检查并构建 AST | 成功返回 AST 根节点索引，失败 `-1` |

## 错误模型

libran 不在库内打印诊断或退出进程，错误通过状态与返回值传给调用方：

1. 前端内部在错误点记录 `ERR_*`：是否带位置、行、列、源文件路径与长度、消息指针与长度。
2. 记录后回退到当前公开入口的调用边界（保存并恢复调用方栈指针与 callee-saved 寄存器）。
3. 公开入口返回 `-1`；调用方检查返回值后读取错误状态并自行输出诊断。

## 模块划分

源码位于 `src/`。直接被汇编的模块使用 `.rasm`，被 `.include` 引入的源码使用 `.rasmh`。

### 共享定义与错误

- `src/defs.rasmh`：运行期状态地址、token/节点布局与种类常量、错误状态、调用保护槽、模块表/use 表布局与文件表地址。
- `src/error.rasm`：错误状态记录、源文件归属记录与库调用边界的错误返回。

### 词法与 token tree

- `src/lexer/lexer.rasm`：词法分析主流程、字符分类、基础扫描与多文件 token 追加。
- `src/lexer/comments.rasmh`：空白与注释扫描。
- `src/lexer/strings.rasmh`：原始字符串、字符串与字符字面量扫描。
- `src/lexer/numbers.rasmh`：数字字面量扫描。
- `src/tree/tree.rasm`：按 `{}`、`[]`、`()` 构建并校验 token tree。

### 语法分析

- `src/parser/parser.rasm`：语法分析入口、全局作用域（含 `fn` / `pub` / `extern` 等声明分发）与 trivia 跳过，并引入各解析片段。
- 声明与类型：
  - `src/parser/function.rasmh`：函数声明、可选调用约定字符串与返回值解析。
  - `src/parser/alias.rasmh`：类型别名声明解析。
  - `src/parser/enum.rasmh`：枚举声明解析（变体序号与 `=` 显式序号、重复/范围/载荷/嵌套枚举诊断）。
  - `src/parser/let.rasmh`：变量声明与可选可变建议（`: mut =`）、引用建议（`: & =`）解析。
  - `src/parser/extern.rasmh`：`extern let` / `extern fn` 声明及调用约定解析（名称为普通 identifier）。
  - `src/parser/type.rasmh`：统一类型解析（含 `mut` 属性、指针、引用、数组、函数项类型及调用约定、元组与空元组）。
  - `src/parser/path.rasmh`：模块路径解析（`::`、`self`、`super`）与路径文本规范化。
  - `src/parser/module.rasmh`：`mod`（内联与文件加载）、`pub` 可见性、`use` 树解析与文件模块目录管理。
  - `src/parser/params.rasmh`：参数列表解析。
- 函数体与表达式：
  - `src/parser/body.rasmh`：函数体与嵌套作用域内容解析，含 `for` / `while` / `break` / `continue` / `return` 以及嵌套 `extern` / `enum` 声明解析。
  - `src/parser/expr_ops.rasmh`：表达式运算符匹配与优先级信息。
  - `src/parser/expr.rasmh`：表达式项、一元运算、优先级爬升、括号/数组/调用与 `match` 表达式及模式解析。
  - `src/parser/messages.rasmh`：语法错误消息文本。

- `src/semantic/semantic.rasm`：语义分析入口、内建类型、全局声明收集、函数签名与作用域表；把普通 `pub` 函数/`let` 标记为链接导出（函数按规则降级有效调用约定），把根模块 `main` 函数隐式标记为链接导出并校验其签名为 `fn((usize, *str)) -> i32`；在收集全局声明前调用 `resolve_modules`。
- `src/semantic/modules.rasmh`：模块准备阶段：构建模块树、收集模块项目与 `use` 绑定、固定点解析导入与重导出、检查可见性、把类型/表达式/模式引用重写为规范路径并展平模块树。
- `src/semantic/types.rasmh`：语义类型解析、类型可变性标志、指针/引用/函数项（含调用约定）/数组/枚举类型（按最大序号选择 1/2/4/8/16 字节大小）、别名引用与循环检测。
- `src/semantic/typeops.rasmh`：类型描述克隆、结构比较、求值类型、求位置与链式匹配、引用建议与数组类型构造、数组访问类型辅助、数组元素可变性退化辅助、内建类型与函数类型（含调用约定比较）辅助。
- `src/semantic/expr.rasmh`：表达式类型推导、解引用、取地址、指针与字符运算、指针比较、`sizeof`、空字符字面量、类型转换、空指针类型与字面量、元组与数组索引、数组访问与转换、数组元素可变性退化、运算符检查、`if` 表达式处理、函数调用与赋值右侧的链式匹配；声明函数类型时嵌入有效调用约定。
- `src/semantic/expr.rasmh` 同时负责 `match` 表达式：仅允许枚举 scrutinee、模式变体同枚举且去重、穷尽性检查（无 `_` 时覆盖全部变体）以及按期望类型/首分支推断分支结果类型。
- `src/semantic/emit.rasmh`：声明、语句、表达式与作用域节点生成，枚举声明与局部枚举类型注册，循环语句与循环作用域处理；显式 `let`、可变建议、引用建议、`return` 语句与函数返回值的链式类型匹配；`extern` / 链接导出与名义/有效调用约定等声明 flags 随节点复制。
- `src/semantic/paths.rasmh`：模块路径规范化（根前缀、`super` 段与段边界校验）。

### 节点存储

- `src/ast/nodes.rasm`：token、token tree、RST 与 AST 节点数组辅助。
