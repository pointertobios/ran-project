# libran

`libran` 是 `ranlang` 语言项目的编译器前端库，负责词法分析、token tree 构建、语法分析、AST 节点存储与
统一类型解析。它不处理命令行、错误诊断的格式化与输出、抽象语法树打印；这些职责属于编译器入口
[`../ranc/`](../ranc/README.md)。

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
| `build_token_tree()` | 按 `{}`、`[]`、`()` 构建 token tree，根写入 `TT_ROOT` | 成功 `0`，失败 `-1` |
| `parse_program(root_tt)` | 解析语法树 | 成功返回 AST 根节点索引，失败 `-1` |

## 错误模型

libran 不在库内打印诊断或退出进程，错误通过状态与返回值传给调用方：

1. 前端内部在错误点记录 `ERR_*`：是否带位置、行、列、消息指针与长度。
2. 记录后回退到当前公开入口的调用边界（保存并恢复调用方栈指针与 callee-saved 寄存器）。
3. 公开入口返回 `-1`；调用方检查返回值后读取错误状态并自行输出诊断。

## 模块划分

源码位于 `src/`。直接被汇编的模块使用 `.rasm`，被 `.include` 引入的源码使用 `.rasmh`。

### 共享定义与错误

- `src/defs.rasmh`：运行期状态地址、token/节点布局与种类常量、错误状态与调用保护槽。
- `src/error.rasm`：错误状态记录与库调用边界的错误返回。

### 词法与 token tree

- `src/lexer/lexer.rasm`：词法分析主流程、字符分类与基础扫描。
- `src/lexer/comments.rasmh`：空白与注释扫描。
- `src/lexer/strings.rasmh`：原始字符串、字符串与字符字面量扫描。
- `src/lexer/numbers.rasmh`：数字字面量扫描。
- `src/tree/tree.rasm`：按 `{}`、`[]`、`()` 构建并校验 token tree。

### 语法分析

- `src/parser/parser.rasm`：语法分析入口、全局作用域与 trivia 跳过，并引入各解析片段。
- 声明与类型：
  - `src/parser/function.rasmh`：函数声明与返回值解析。
  - `src/parser/alias.rasmh`：类型别名声明解析。
  - `src/parser/let.rasmh`：变量声明解析。
  - `src/parser/type.rasmh`：统一类型解析。
  - `src/parser/params.rasmh`：参数列表解析。
- 函数体与表达式：
  - `src/parser/body.rasmh`：函数体与嵌套作用域内容解析。
  - `src/parser/expr_ops.rasmh`：表达式运算符匹配与优先级信息。
  - `src/parser/expr.rasmh`：一元、优先级爬升与原子表达式解析。
  - `src/parser/messages.rasmh`：语法错误消息文本。

### 节点存储

- `src/ast/nodes.rasm`：token、token tree 与语法树节点数组辅助。
