# ranc

`ranc` 是 `ranlang` 语言项目的编译器入口。它负责命令行解析、源文件读取、调用前端库 `libran`（RST 解析
与语义分析）、错误诊断输出、可选 AST 打印以及把 AST 转换为 `rasm` 汇编文本的后端；入口文件是根模块，
`mod name;` 会加载同目录的 `name.ran` 文件子模块，全部模块在一次编译中处理。

实现使用项目自身工具链（`rasm`、`rld` 与 `std`）构建，不依赖外部工具。项目整体结构见
[`../../README.md`](../../README.md)，开发约束见
[`../../.ai/rules.md`](../../.ai/rules.md) 与 [`../../AGENTS.md`](../../AGENTS.md)；前端库见
[`../libran/README.md`](../libran/README.md)。

## 使用

```sh
./.install/ranc [--verbose-ast] [--export-tree <path>] [--export-rasmh <path>] [--import-tree <path>]... -o/--output <path> <file>
```

- 输出文件选项必选：`-o <path>` 与 `--output <path>` 等价，生成的 `rasm` 汇编只写入该文件；缺少该选项时
  报用法错误。生成的汇编不会写到标准输出。
- 默认行为：对源文件做前端分析后生成 `rasm` 汇编文本并写入输出文件，退出 0；标准输出无内容。
- `--verbose-ast`：向标准输出打印 `AST` 标题与抽象语法树；可与 `-o`/`--output` 同用，此时 AST 写标准输出，
  汇编仍只写输出文件。
- `--export-tree <path>`：在当前翻译单元语义分析完成后，另建一套仅含导出项的 AST 并序列化到 `<path>`：
  从根模块开始保留所有纯 `pub` 模块链中的 `pub` 声明（根模块的 `pub` 声明同样保留），保留规范路径中的
  模块前缀；类型别名与枚举原样保留；函数声明改为 `extern`（清除链接导出标记并去掉函数体，按 `extern`
  规则调整有效调用约定），`let` 声明改为 `extern`（去掉初始化表达式，仅保留类型）。该选项可与正常编译同用，
  导出发生在 `--import-tree` 合并之前；重复指定报用法错误。
- `--import-tree <path>`：读取 `--export-tree` 生成的序列化 AST，把其中的顶层声明接到当前翻译单元 AST 根节点
  的子链末尾；可多次指定，按出现顺序依次接入。导入的声明不重新参与语义分析，但会出现在 `--verbose-ast`
  输出与后端代码生成中（`extern` 函数/变量输出为 `.extern`）。导出树文件不可读或格式非法时报错退出。
- `--export-rasmh <path>`：为当前翻译单元的链接导出符号生成供 `rasm` 程序 `.include` 的 `.rasmh` 头文件：
  遍历当前 AST 顶层中带链接导出标记且非 `extern` 的函数与 `let`（即普通 `pub` 声明与隐式导出的 `main`），
  按规范路径将 `::` 转换为 `.`，每个符号输出一行 `    .extern <符号>`。符号顺序与 AST 顶层声明顺序一致；
  文件不可写时报错退出；重复指定报用法错误。
- 参数：选项可出现在文件路径前后；缺少文件路径、出现多个文件路径、缺少输出路径、重复输出选项或 `-o`/tree
  选项缺少后续路径参数时报用法错误。
- 失败：向标准错误输出 `ranc: error: <原因> at <行>:<列>`（无法定位时省略行列），退出 1；模块文件中的错误会在
  行列前加上源文件路径，例如 `at dir/util.ran:1:5`。

## 语言语法

完整的词法与语法产生式由文末 [EBNF 文法](#ebnf-文法) 统一给出。本节说明 RST 解析行为；类型系统的语义
解析见下一节。

### 声明

声明可出现在全局词法作用域、函数体与嵌套作用域，语法见 EBNF 的 `Program`、`Declaration` 与 `Block`。

- **函数声明**：参数列表可为空并允许尾随逗号；参数与返回类型参与函数签名与名称解析。`fn` 后可、函数名
  前可选写一个字符串字面量表示调用约定，默认 `"ranlang"`，仅支持 `"ranlang"`、`"C"`、`"stdcall"`，
  其他字符串报调用约定非法。
- **调用约定降级**：名义调用约定为 `"ranlang"` 的函数在 `extern` 声明或普通 `pub` 链接导出声明下有效调用
  约定退化为 `"C"`，名义仍为 `"ranlang"`；显式 `"C"` / `"stdcall"` 保持自身。普通 `fn` 默认名义与有效均为
  `"ranlang"`。
- **返回值**：返回值类型可省略，省略时默认为 `()`，`ReturnType` 节点始终生成。
- **类型语法**：所有类型位置共用 EBNF 的 `Type` 规则；类型可以是模块路径、圆括号/元组、函数项类型，或
  前缀 `mut`、`*`、`&`。`mut` 是类型自身的可变性属性而不是独立的类型层：`mut T` 表示可变的基础/元组类型，
  `mut *T` 表示可变指针；引用类型自身不可为 `mut`，因此 `mut &T`（以及对解析后为引用的类型或别名加
  `mut`）非法。`*mut T` 与 `&mut T` 分别表示指向可变 `T` 的指针与引用可变 `T` 的引用。语法阶段每个
  `Type` 的前缀最多出现一个 `mut`（嵌套 `Type` 可各自带一个），连续两个 `mut` 属于语法错误；`mut` 的
  语义合法性（如展开括号/别名后重复 `mut`、引用不可 `mut` 等）由语义分析阶段判定。`(T)` 直接展开为单个
  类型 `T`（不生成额外包装节点）；`(T,)` 是单元素元组；`(T1, T2, ...)` 是元组类型，允许尾随逗号并支持
  任意嵌套；`()` 是空元组，与其它元组使用相同结构（不区分独立的单元类型）。`fn [约定](T1, ..., Tn)` 是函数项
  类型，`fn` 后、括号前可写调用约定字符串（`"ranlang"`、`"C"`、`"stdcall"`，默认 `"ranlang"`），
  调用约定属于函数类型信息；参数类型列表允许为空与尾随逗号，可选的 `-> T` 指定返回类型，省略时默认为
  `()`；函数项类型同样可带 `mut` 前缀，也可作为 `*`、`&` 的内层类型。数组类型写作 `[T; N]`，其中 `T`
  为元素类型，`N` 为 `usize` 整数字面量（允许无后缀、`usize` 后缀与十六/二/八进制）；数组类型可嵌套，
  也可带 `mut` 前缀。
- **`let` 声明**：类型标注可选；也可写可变建议 `let <name>: mut = <expr>;` 或引用建议
  `let <name>: & = <expr>;`。可变建议下 `mut` 后直接跟 `=`，右侧表达式以无期望类型求值，取其求值类型并加上
  外层 `mut` 作为变量类型（无后缀整数字面量仍按默认规则，如 `let x: mut = 1;` 的 `x` 为 `mut usize`），使变量
  可被赋值；引用建议下 `&` 后直接跟 `=`，右侧表达式以无期望类型求值，已是引用则直接使用，否则添加一层引用。
  初始化器按完整表达式解析；关键字在词法阶段只是普通 identifier，在声明位置按上下文识别。
- **类型别名**：语义分析阶段检查可见性、重名与循环，详见下一节。
- **枚举声明**：`enum Name { Variant, ... }`，变体为不带值的标识符，允许尾随逗号与空枚举；枚举声明可出现在
  与函数声明相同的作用域（模块级、函数体与嵌套块），模块级支持 `pub` 可见性。枚举体内不能嵌套声明枚举，
  变体重复、携带载荷（如 `A(i32)`）以及嵌套 `enum` 均在语法阶段报错。变体默认序号从 0 开始按声明顺序递增，
  也可写 `Variant = <integer literal>` 指定当前变体序号（支持十进制/十六/二/八进制与可选 `usize` / `u128` 后缀），其后
  未显式指定序号的变体从该序号加 1 继续递增；序号必须在 `0..=340282366920938463463374607431768211455`（u128 最大值）范围内且不得重复。
- **外部声明**：`extern let` 与 `extern fn` 用于补充当前模块中外部程序符号的类型信息；名称是普通
  identifier，不接受绝对全路径名。它们复用 `Let` / `FunctionDecl` 节点并带 `extern` 标记，`extern let`
  只含 `Type` 子节点，`extern fn` 不含 `Body`，返回值规则与普通 `fn` 相同，并可在 `fn` 后写调用约定字符串
  （默认 `"ranlang"` 在 `extern` 下有效约定退化为 `"C"`）。跨翻译单元时可通过同名 `mod` 声明与外部链接符号对齐。
- **模块声明**：`mod name { ... }` 为内联模块，`mod name;` 为文件模块；模块可带可见性。文件模块只在当前模块目录
  查找 `name.ran`，不支持 `name/mod.ran`；其子模块目录为 `name/`。模块声明只能出现在模块级，不能出现在函数体内。
- **`use` 声明**：支持 Rust 风格路径、`as` 别名、`{...}` 分组（可嵌套）、`self`、`super` 与末尾 `*` glob；
  模块级与函数体内均允许。`use` 绑定在语义阶段解析为规范目标路径，不生成运行期实体。
- **导入冲突**：同一模块、同一命名空间下显式导入重名，或显式导入与本地项目/子模块同名时报错；多个 glob 为同一
  名称引入不同目标时报歧义；显式导入优先于 glob，本地项目优先于 glob。
- **可见性**：支持 `pub`、`pub(self)`、`pub(super)`、`pub(in path)`；默认私有。`pub` 控制模块树内可见性；
  模块级带普通 `pub` 的函数与 `let` 同时作为链接导出项（代码生成输出 `.export`，函数按上述规则降级调用
  约定），`pub(self)` / `pub(super)` / `pub(in path)` 只控制可见性。重导出使用 `pub use`。

### 模块路径

类型、表达式项（函数项、变量项与枚举变体 `E::V`）以及 `use` 路径支持用 `::` 分隔的模块路径。

- **根路径**：路径以 `::` 开头表示从根模块开始；单独的 `::` 表示根模块本身。
- **相对路径**：不以 `::` 开头时从当前模块解析；`self::` 表示当前模块，`super::` 表示父模块，可连续写多个
  `super`。`self` / `super` 只能出现在路径开头（`use` 允许末尾 `self` 表示导入父模块本身）；对根模块求
  `super` 报错。
- **模块查找**：单段名称先搜索当前函数局部作用域，再搜索当前模块的项目与 `use` 绑定；多段路径从模块逐级查找
  子模块、项目与重导出绑定，不会自动向父模块搜索。
- **空白与规范化**：路径各段及 `::` 两侧允许空白与注释，但 `::` 的两个冒号必须相邻。语义阶段会把模块项目
  引用改写为规范路径（根模块项目为 `name`，子模块项目为 `a::b::name`），AST 与符号表使用规范路径。
- **符号名**：生成汇编时，将符号完整路径中的 `::` 替换为 `.`，根模块无前缀；例如 `math::add` 生成 `math.add`，
  根模块 `main` 仍为 `main`。
- **文件模块目录**：入口文件所在目录是根模块目录；在当前目录 `mod foo;` 只加载 `foo.ran`，其子模块目录为
  `foo/`。重复加载同一文件或循环加载会报错。

### 函数体与嵌套作用域

函数体与嵌套作用域使用同一套块内容规则，语法见 EBNF 的 `Block`。

- 函数体与嵌套作用域末尾可选出现一个不带 `;` 的末尾表达式。
- 嵌套作用域块本身是一个表达式，可作为任意位置的操作数；作为块项时 `;` 可省略，但始终表示为
  `Statement` -> `Expression scope`。
- 块项位置单独的 `;` 生成无子节点的 `Statement` 空语句。
- 块项还可以是 `for` 循环、`while` 循环、`break`、`continue` 与 `return` 语句；`for` 与 `while` 的循环体使用
  `Block` 语法并表示为 `Body` 节点，`break`、`continue` 与 `return` 语句必须带结尾 `;`。
- 这里的“词法作用域”指词法阶段由 `{}` 产生的嵌套内容；语法意义上的“作用域”通常指函数体内的嵌套
  作用域块，不包括函数声明、类型别名等已有自身语法含义的节点内部。

### 表达式

表达式、圆括号、函数调用、运算符优先级与结合性见 EBNF 的 `Expression` 产生式。

- **表达式项**：表达式中不可再拆分子节点的最小表达式，例如函数项、变量、常量；对应 EBNF 的
  `ExpressionItem`。
- **布尔字面量**：`true` 与 `false` 在表达式项位置识别为布尔字面量，RST 输出为 `Expression literal`。
- **`if` 表达式**：语法为 `if <expr> {} [else {}]`；两个分支是嵌套作用域块表达式；RST 为 `Expression if`，
  依次包含条件表达式、then 分支与存在时的 else 分支。语义见下一节。
- **`match` 表达式**：语法为 `match <expr> { <pattern> => <expr>, ... }`，当前只支持对枚举做 `match`；
  模式为枚举变体路径或通配符 `_`；`=>` 后的表达式为块、`if` 或 `match` 时可省略其后的逗号；
  RST 为 `Expression match`，依次包含被匹配表达式与各 `MatchArm`（模式与分支表达式）。
- **一元 `+`**：与 `-`、`~` 一样作为一元数字运算解析，RST 为 `Expression +`。
- **一元 `&`**：取地址运算解析为 `Expression &`；语义见下一节。
- 圆括号的含义取决于上下文：
  - **作为表达式本身出现时**：`()`、`(a)`、`(a, b,)` 都是 `Expression paren` 表达式。
  - **后缀位置**：`()` 与 `(a, b)` 是函数调用表达式。
- 调用可连续嵌套，例如 `f(a)(b)`、`(f)(a)`、`{...}(a)`；RST 中调用为 `Expression call`，包含
  `Callee`（被调用表达式）与 `Args`（实参列表）。
- 多字符运算符由相邻的单字符标点 token 组成，中间不能有空白或注释。
- `.` 为最高优先级的二元运算符，与函数调用同属后缀链并左结合；两侧允许空白与注释。RST 为
  `Expression .`，左、右各有一个表达式子节点。目前只允许 `<tuple expr>.<usize literal>` 形式的元组
  索引语法（右操作数位置也只按 PrimaryExpression 解析），语义见下一节。
- 圆括号只改变运算树结构，但会生成独立的 `Expression paren` 节点包裹内部表达式。
- 数组表达式写作 `[e1, e2, ...]`（允许为空或尾随逗号），RST 为 `Expression array`，其子节点依次为各元素表达式。
- 后缀位置还可以写 `<arr expr>[<index expr>]` 数组索引，与 `.`、调用同属后缀链并左结合；RST 为 `Expression []`，
  左、右各有一个表达式子节点；方括号内只接受单个表达式。

## 词法分析

token 类型为 `identifier`、`literal`、`punctuation`、`whitespace`、`comment`、`eof`。空白与注释保留在
token 序列与 token tree 中，但在语法分析阶段作为 trivia 消费，不进入 RST 或 AST；词法阶段不区分关键字。
具体词法形式见文末 [EBNF 文法](#ebnf-文法) 的词法产生式。

### token 规则

- **whitespace**：连续空白合并为一个 token。
- **comment**：`//` 行注释；`/* ... */` 块注释，支持嵌套。
- **punctuation**：仅单字符符号；多字符符号由解析阶段从相邻标点 token 组合。
- **eof**：输入末尾的结束 token。
- **非法输入**：标记为合法 token 类型的非法子类——未知字节为无效 punctuation，未结束/非法转义等为无效
  literal，未结束块注释为无效 comment；语法阶段遇到无效 token 时报错。

### token tree

- 根节点表示全局词法作用域；每对 `{}` 内的内容称为词法作用域。
- 括号不匹配（未闭合、多余闭合或种类不匹配）在构建 token tree 时报告位置。

## 语义分析

语义分析读取 RST，解析类型系统、推导并检查表达式类型，并生成包含声明、语句与表达式的完整 AST。

### 类型系统

- **内建类型**：`char`（Unicode 码点）、`str`（UTF-8 字符串，内部由 `usize` 长度与 UTF-8 字节序列组成）、`bool`、
  `nullptr`（空指针类型）、`i8`–`i128`、`u8`–`u128`、`isize`、`usize`。
- **大小未定类型**：类型本身永远没有固定大小、只有类型的值被创建时才确定内存大小的类型称为大小未定类型。当前只有
  `str` 是大小未定类型；包含 `str` 的元组或数组同样递归地大小未定；其它类型（包括指向 `str` 的指针与引用）均有固定大小。
- **内建类型的声明语义**：内建类型被视为在全局作用域中定义的独立类型声明，与用户 `type` 别名参与同一套
  类型同名检查，不能通过别名重新定义。
- **元组与括号**：`()` 是空元组，不是独立于元组之外的类型；`(T)` 直接解析为 `T`；`(T,)` 是单元素
  元组；`(T1, T2, ...)` 是元组类型，允许尾随逗号并支持任意嵌套。
- **类型可变性**：`mut` 是类型自身的属性而不是独立的类型层；每层类型最多有一个 `mut`。`mut T` 为可变
  的基础/元组类型，`mut *T` 为可变指针；引用类型自身不可带 `mut`，因此 `mut &T`（以及对解析后为
  引用的类型或别名加 `mut`）非法。`*mut T` 与 `&mut T` 分别是“指向可变 `T` 的指针”与“引用可变
  （如通过括号或别名产生重复 `mut`、对引用或已可变类型加 `mut` 等）在语义分析阶段检查；语法阶段
  只限制每个 `Type` 前缀最多一个 `mut`（嵌套 `Type` 可各自带一个），不判定这些语义合法性。
- **表达式类型与求值类型**：表达式类型保留声明或推导出的原始类型（含其可变性）；在参与求值或没有特殊
  说明的上下文中使用其“求值类型”：先展开别名，逐层剥离所有最外层引用，全部剥离后再剥掉剩余最外层
  类型自身的一次 `mut`（无论它是可变指针还是可变值）。当前所有类型都是默认拷贝类型，因此这次剥离
  `mut` 本质上是拷贝语义；未来默认移动类型在求值中不得剥离 `mut`。例如 `&T → T`、`&mut T → T`、
  `mut *T → *T`、`*mut T → *mut T`；字面量永远是非 `mut` 的；变量、函数调用与解引用保留其原始
  类型中的可变性与包装，运算符与 `if` 的结果使用求值类型。
- **表达式传递语义**：`let` 绑定、赋值、函数实参、函数返回以及元组/数组/`if`/作用域等表达式结果写入目标存储时，
  按表达式类型的默认传递语义处理。当前所有类型都是默认拷贝类型：默认拷贝的值在传递时复制，目标与源互不影响；
  未来会提供为类型规定默认语义的语法，届时默认移动类型在传递时按移动处理。`str` 不例外：默认拷贝的 `str` 值
  每次传递都深拷贝整段 UTF-8 字节序列（参数或 `let` 的类型标注未写 `&` 时按值复制），引用 `&str` 或指针 `*str` 只传递引用/指针本身；深拷贝只使用寄存器/当前函数栈空间，不产生隐式堆分配。
- **链式匹配**：显式标注类型的 `let`、赋值右侧、函数实参与函数末尾返回值要求表达式原始类型（展开别名后）在链上某一步与
  目标类型（展开别名后，不再剥掉目标自身的 `mut`）相等：链上先逐层剥离引用，引用全部剥离后，对默认
  拷贝类型可再剥掉一次剩余最外层类型的 `mut`。例如 `let x: i32 = r`（`r: &i32` 或 `r: &mut i32`）
  可通过链式匹配，而 `let x: mut i32 = 1`、`let x: &i32 = 1` 以及 `let x: &i32 = r`（`r: &mut i32`）
  报错。其它上下文（`if` 分支、运算符、圆括号/元组元素等）按求值类型匹配。
- **可变建议 `let x: mut = e;`**：初始化表达式以无期望类型求值，未定整数字面量先按默认规则确定；随后取其
  求值类型（展开别名、剥离引用与最外层 `mut`）并设置外层 `mut` 作为 `x` 的类型。因此 `x` 可求位置并赋值，
  例如 `let x: mut = 1;` 的 `x` 为 `mut usize`，`let x: mut = r;`（`r: &mut i32`）的 `x` 为 `mut i32`。
- **引用建议 `let r: & = e;`**：初始化表达式以无期望类型求值，未定整数字面量先按默认规则确定；若求值得到的
  原始类型（展开别名后）已是引用则直接使用该类型，否则以该原始类型为内层类型添加一层引用（保留其外层
  `mut`）。例如 `let r: & = x;`（`x: mut i32`）的 `r` 为 `&mut i32`，`let r: & = q;`（`q: &i32`）仍为 `&i32`。
- **求位置与位置类型**：求位置是与求值不同的操作。表达式项（标识符/路径、字面量等）、指针解引用 `*`
  与元组索引 `.` 表达式可以求位置；其它表达式（括号、调用、运算、`if` 等）即使类型带有 `mut` 或为
  `&mut T` 也不能求位置。对 `mut T` 求位置得到 `&mut T`，对 `&mut T` 求位置仍得到 `&mut T`；
  该 `&mut T` 称为求位置类型，其中的 `T` 称为位置类型。非 `mut` 表达式（含 `&T`）无法求位置并报错。
  函数项虽然属于表达式项，但函数项总是不可变的，因此求位置会因非 `mut` 而失败。元组索引对其左表达式
  对应的元素类型求位置；若左表达式的类型指向可变元组位置（如 `mut (T1, T2)`、`*mut (T1, T2)` 的解引用
  结果或 `&mut (T1, T2)`），元素类型继承可变性，因此 `t.0 = ...`、`(*p).0 = ...`、`r.0 = ...` 均可写；
  元素类型自身带 `mut`（如 `(mut T1, T2)`）时同样可写。
- **数组索引引用**：数组或数组引用的索引结果 `arr[i]` 是元素引用：若数组表达式原始类型对应的数组可变性为可变
  （`mut [T; N]`、`&mut [T; N]`）或元素类型自身带 `mut`，结果为 `&mut E`，否则为 `&E`；因此 `ma[i] = ...`
  可写，而不可变数组的索引赋值报错。数组索引表达式也按上述求位置规则取位置类型。
- **元素可变数组退化**：当表达式以不可变数组类型为期望类型求值时，元素可变或外层可变的数组可退化为不可变数组：
  按数组层级比较并剥去源数组元素及数组自身的 `mut`（例如 `[mut T; N]` 与 `mut [mut T; N]` 均可求值为
  `[T; N]`，`[[mut T; N]; M]` 可求值为 `[[T; N]; M]`），退化后的类型写回该表达式的 AST `Type` 与求值结果；
  `&mut` 引用自身的可变性不因该规则退化为 `&`，不可变数组也不能升级为可变数组。该退化适用于 `let` 标注、
  赋值、函数实参、返回值、`if` 分支、数组元素等携带期望类型的上下文，并同样在链式匹配中生效。
- **别名引用**：AST 中保留别名引用节点 `Type alias=<name>`，节点内部记录解析目标；内建类型引用输出
  `Type builtin=<name>`；元组输出 `Type tuple` 与 `Types`。
- **枚举类型**：枚举声明引入独立类型命名空间中的类型，类型描述输出 `Type enum=<name>`。枚举大小取决于所有
  变体的最大序号：最大序号不超过 255、65535、2^32-1、2^64-1 时分别为 1、2、4、8 字节，否则为 16 字节；空枚举按 1 字节处理，
  大小超过 8 字节时对齐按 8 字节。
- **枚举变体表达式**：`E::V`（支持模块路径与 `use` 导入，如 `use m::E::*;` 后可直接使用 `V`）的类型为对应
  枚举类型，值是该变体的序号。枚举类型之间可做 `==`、`!=` 与 `<`、`>`、`<=`、`>=` 比较（按无符号序号比较，
  结果类型为 `bool`），不同枚举类型比较报类型不匹配；枚举不参与算术、位运算或逻辑运算。显式 `as` 支持枚举与
  整数类型互相转换（枚举转为整数得到序号，整数转为枚举按枚举实际大小保留低位）。枚举都是默认拷贝类型，赋值与
  传值按枚举实际字节大小复制。
- **循环别名**：类型别名循环引用报错。
- **函数项类型**：函数项的类型为 `fn [约定](P1, ..., Pn) -> R`，也可用 `Type` 语法写出（省略 `-> R` 时返回类型
  为 `()`）；参数类型列表、返回类型与调用约定都相同的函数类型才相同；调用约定默认 `"ranlang"`。RST 中输出
  `Type function`，显式或非默认约定时附加 ` conv=<约定>`；语义 AST 的函数项类型记录有效调用约定（`extern`
  声明或普通 `pub` 链接导出函数按降级规则得到的约定即其函数类型约定），非 `"ranlang"` 或显式时同样打印
  ` conv=<约定>`。
  子节点依次为参数类型列表 `Types` 与返回类型 `Type`。
- **类型等价**：比较类型时展开类型别名并按结构逐项比较，同时比较最外层可变性；枚举类型要求规范枚举名相同；
  元组、指针与引用类型要求
  对应子类型相等且种类相同，函数类型要求参数列表、返回类型与调用约定均相同，数组类型还要求长度相同。

### 作用域与命名

- **单段名称**：不含 `::` 的名称按作用域规则搜索，先搜索当前函数局部作用域，再搜索当前模块的项目与 `use`
  绑定；顺序有关作用域内从后往前搜索，直到当前模块级；顺序无关的模块级不存在重名，搜索顺序任意。
- **带路径名称**：含 `::` 的路径名称不搜索局部作用域；`::` 从根模块开始，`self` 从当前模块开始，`super`
  从父模块开始，普通相对路径从当前模块开始逐段查找子模块、项目与 `use` 绑定，不自动向父模块搜索。
- **模块树**：所有内联模块与文件模块参与同一棵模块树；模块级项目收集和 `use` 绑定解析顺序无关（固定点解析），
  函数体内局部声明仍按顺序可见。`use` 解析、可见性与重导出在语法分析后的模块准备阶段完成，随后模块被展平为
  带规范路径名的项目列表供后续语义分析与代码生成使用。
- **全局作用域**顺序无关：采用广度优先的收集与解析，所有模块级声明互相可见（允许前向引用），但跨模块访问须满足
  可见性规则（默认私有、`pub`、`pub(self)`、`pub(super)`、`pub(in ancestor)`，以及 `pub use` 重导出）。
- **函数体及其内部嵌套块**顺序有关：采用深度优先解析，声明仅在其声明位置之后可见。
- **循环作用域**：`for` 语句本身构成一个嵌套作用域，其可选 `let` 声明仅在其后的条件、步进表达式与
  循环体内可见，循环结束后不可见；`for` 的循环体是 `for` 作用域内的嵌套作用域。`while` 不额外创建自身
  作用域，其循环体是当前作用域内的嵌套作用域；循环体内的声明不会泄漏到外部，并可遮蔽外层及 `for` 的声明。
- **命名空间**：类型拥有独立命名空间；函数与变量共享命名空间。
- **同名类型**：任何作用域都拒绝同名类型（包括内建类型、同作用域重复与外层遮蔽）。
- **同名函数/变量**：顺序无关作用域内当前作用域不能互相遮蔽（全局重复声明报错）；顺序有关作用域内可按
  顺序遮蔽外层及同作用域先前声明（函数与 `let` 使用同一规则）。
- **未找到名称**：表达式项名称按上述规则搜索不到时报告 `unknown name` 错误。
- 语义与枚举相关错误包括重复枚举变体、重复枚举序号、非法/越界枚举序号、枚举内嵌套枚举、变体携带载荷、未知枚举变体、不同枚举类型间的比较或转换；
  其它语义错误包括未知类型、未知名称、重复类型名、循环类型别名、重复声明名、非法 `mut`（重复 `mut`、对引用类型使用
  `mut` 等）、非法求位置、类型不匹配、运算符类型错误、非法类型转换、条件或分支类型错误、循环条件类型错误、循环体外
  `break`/`continue`、解引用非指针类型、非法指针运算、调用参数错误、非法整数字面量后缀、非法数组长度字面量、
  非法数组索引类型与子类型不匹配的数组转换。

### 字面量与类型推断

- **整数后缀**：带后缀整数（如 `1i32`、`0x1Fu8`）的后缀必须是内建整数类型名，否则报错；结果类型就是该后缀
  对应的内建整数类型。
- **无后缀整数**：先保持未定类型，由表达式上下文的期望类型确定；上下文无法确定时，没有 `+`/`-` 前缀默认
  为 `usize`，有 `+`/`-` 前缀默认为 `isize`。
- **其它字面量**：`true` / `false` 类型为 `bool`，字符字面量为 `char`，字符串字面量为 `str`；`nullptr` 是空指针字面量。
- **`nullptr` 类型与字面量**：`nullptr` 既是内建空指针类型，也是空指针字面量。表达式位置的 `nullptr` 输出为
  `Expression literal text="nullptr"`；无期望类型时其类型为 `nullptr`，当期望类型解别名后是指针类型 `*T`（含
  `*mut T`、`mut *T` 等）时，字面量求值为该期望指针类型，可用于指针标注、赋值、函数实参、返回值与元组元素等位置。
  只有字面量具有这种按期望指针类型求值的能力；类型为 `nullptr` 的变量仍按普通类型匹配。
- **`nullchar` 字面量**：`nullchar` 是 `char` 类型的字面量，表示内部值为非法 Unicode 码点的哨兵；表达式位置输出
  `Expression literal text="nullchar"`，类型为 `char`。`char` 的内部值为非法 Unicode 码点时与 `nullchar` 比较相等。
- **字面量可变性**：所有字面量的类型均为非 `mut` 的原始类型。
- **期望类型传播**：期望类型来自 `let` 标注、函数调用实参、`if` 分支、圆括号/元组/数组元素、运算符另一侧、移位
  左侧以及函数体末尾表达式等上下文；普通上下文按求值类型匹配，显式 `let`、赋值右侧、函数实参与函数返回值
  另做链式匹配（函数实参求值过程中的期望类型检查同样按链式匹配）；未定类型本身不视为错误。携带数组期望类型的求值
  允许元素可变或外层可变的数组按“元素可变数组退化”规则退化为不可变数组。
- **圆括号表达式**：`()` 为空元组类型；`(e)` 的类型为 `e` 的类型；`(e1, e2, ...)` 为由各元素类型组成的
  元组类型；任一元素未定时整个表达式为未定类型。
- **数组表达式**：`[e1, e2, ...]`（允许空数组与尾随逗号）是数组表达式；若期望类型（展开别名并剥离引用与
  外层 `mut`）是数组类型 `[T; N]`，则各元素以 `T` 为期望类型按链式匹配求值，结果类型为
  `[T; <实际元素个数>]`；否则先以无期望求值第一个元素，取第一个元素的求值类型作为元素期望类型与结果元素
  类型，再以该期望类型求值其余元素；空数组且无期望类型时结果类型未定。元素个数与目标数组长度不一致在
  期望类型检查时报类型不匹配。

### 表达式类型规则

以下规则中的操作数、条件与分支类型默认先取求值类型（见上节“类型可变性与求值类型”）。

- **`if` 表达式**：条件表达式的求值类型必须为 `bool`（未定类型时不报错）；两个分支的求值类型必须相同；
  `if` 表达式的结果类型为该求值类型。缺少 `else` 时视为存在一个隐含空分支（类型为 `()`），因此 then
  分支的求值类型必须为 `()`。
- **`match` 表达式**：被匹配表达式的求值类型必须为枚举类型；每个变体模式必须解析为同一枚举类型的不同变体，
  `_` 为通配符且最多出现一次，重复模式或重复通配符报错；若没有 `_`，分支必须覆盖该枚举的全部变体，
  否则报非穷尽错误。分支结果类型与数组推断方式相近：有期望类型时各分支以期望类型求值并采用该类型；
  无期望类型时以首个分支推断结果类型作为其余分支的期望类型；各分支最终类型均需与结果类型匹配。
  `match` 可出现在任意表达式位置，作为语句使用时与 `if` 一样允许省略末尾分号。
- **函数调用**：被调用表达式的求值类型必须是函数项类型或函数项指针类型（指向函数项的 `*T`）；按函数参数
  列表检查实参个数，并要求每个实参表达式以其形参类型作为期望类型参与求值；实参求值过程中的期望类型检查与
  最终类型都按链式匹配（求值过程中第一次与形参类型相同的类型即通过），否则报错；调用表达式的结果类型为函数
  返回类型（保留其原始包装）；被调用表达式未定时调用结果也为未定类型。
- **解引用 `*`**：一元 `*` 先对其操作数取求值类型，要求该类型为指针类型 `*T`（操作数最外层 `mut` 已在
  求值类型中剥掉）；引用已被求值类型剥离，因此引用不能被 `*` 解引用，否则报错。解引用会把指针以及
  指针自身的可变性一起解掉，表达式类型为指针的内层类型 `T`，并保留 `T` 自身的可变性（如 `*mut i32`
  解引用结果为 `mut i32`，`mut *i32` 解引用结果为 `i32`）。
- **取地址 `&`**：一元 `&` 取其操作数的表达式原始类型（未定整数字面量先按默认规则确定），结果类型为指向该
  类型的指针 `*T`；不使用求值类型，因此保留操作数类型的可变性与引用包装（例如 `x: mut i32` 时 `&x` 为
  `*mut i32`，`&*p` 得到 `p` 的指针类型）。
- **算术与位运算**：操作数的求值类型必须是整数类型且两侧相同（无后缀整数字面量按上下文统一），结果类型为
  统一后的求值类型。`+`、`-` 还支持指针运算：指针 `*T` 与整数运算得到该指针的求值类型 `*T`（`+` 两侧顺序
  均可，`-` 仅允许指针在左，整数一侧在未定类型时默认为 `usize`）；两个指针相加非法；两个指针相减得到偏移量，
  结果类型为 `isize`；`*`、`/`、`%` 仍只接受整数。
- **移位**：左操作数的求值类型必须是整数类型，右操作数的求值类型必须是 `usize`（未定整数字面量按 `usize`
  处理），结果类型为左操作数的求值类型；无符号整数做逻辑移位，有符号整数做算术移位。
- **比较**：两侧的求值类型必须是相同的整数类型，或相同的枚举类型，结果为 `bool`。
- **逻辑运算**：`&&`、`||`、`!` 的操作数的求值类型必须是 `bool`，结果为 `bool`。
- **一元数字运算**：`-`、`+`、`~` 接受整数求值类型，结果类型为该求值类型。
- **`sizeof` 运算符**：接受表达式或大小已定的类型操作数，写作 `sizeof(<expr>)` 或 `sizeof(<Type>)`（也支持一元前缀形式）；对表达式取其类型的固定内存大小，对类型取其类型的内存大小，结果类型为 `usize`；`str` 及包含 `str` 的元组或数组等大小未定类型报错（如 `sizeof(str)` 非法）；操作数类型未定时结果保持未定。
- **字符比较**：`char` 与 `char` 的 `==`、`!=` 比较结果为 `bool`；`<`、`>`、`<=`、`>=` 以及字符与非字符混合比较仍按整数比较规则报错。
- **指针比较**：指针类型（求值类型 `*T`）支持 `==`、`!=`，两侧指针求值类型须相同；指针与 `nullptr`（任一顺序）
  以及两个 `nullptr` 之间也可比较，结果为 `bool`；`<`、`>`、`<=`、`>=` 仍只接受整数。运行时若指针经
  `as usize` 产生的值为 `0`，该指针与 `nullptr` 相等，`nullptr` 与自身相等。
- **字符运算**：`char + 整数`、`整数 + char` 与 `char - 整数` 的结果类型为 `char`，整数侧须为整数求值类型（未定整数字面量按默认规则确定）；`char + char`、`char - char` 与 `整数 - char` 等组合报错。
- **类型转换 `as`**：优先级低于一元运算符、高于乘除并左结合，右侧为目标 `Type`。操作数不以目标类型为期望类型，
  按无期望求值；未定整数字面量先按默认规则确定。操作数求值类型与目标类型（解别名后）必须属于：任意两种整数类型
  之间互相转换；`char` 转换为 `u32`（Unicode 码点）；`str` 转换为 `(usize, *u8)`（依次为 UTF-8 字节长度与
  指向原始 UTF-8 字节序列的指针）；数组或数组引用转换为 `(usize, *T)` / `(usize, *mut T)`（依次为元素个数与
  指向紧密排列元素序列首元素的指针），其中指针的内层可变性必须与源数组表达式原始类型对应的数组可变性一致
  （不可变数组只能转为 `(usize, *T)`，可变数组可变性随元素类型传递后只能是 `(usize, *mut T)`）；
  `usize` 转换为任意指针类型 `*T`（包括 `*mut T` 等）；任意指针类型或 `nullptr` 类型转换为 `usize`；
  `usize` 或 `nullptr` 类型转换为任意指针类型；枚举类型可转换为任意整数类型（得到变体序号），任意整数
  类型也可转换为枚举类型（按枚举实际大小保留低位，同枚举类型之间也允许显式转换）；其余组合（指针与指针、非 `usize` 整数与指针、除数组外的
  引用/元组/函数项等非标量类型）报错。结果类型为目标类型本身；操作数类型未定时结果保持未定。
- **赋值 `=`**：左侧表达式不进行求值而进行求位置（见上节“求位置与位置类型”），赋值表达式的结果类型为
  求位置得到的求位置类型 `&mut T`。右侧表达式以位置类型 `T` 作为期望类型参与求值，并要求其求值过程
  中第一次与位置类型相同的类型匹配（链式匹配），否则报错；左侧类型未定时结果保持未定。
- **元组索引 `.`**：目前只允许 `<tuple expr>.<usize literal>`；左表达式的求值类型必须是元组类型，右表达式
  必须是整数字面量且其类型为 `usize`（无后缀整数字面量在该位置按 `usize` 处理，也允许 `usize` 后缀以及
  十六/二/八进制整数字面量）。序号从 0 开始，结果类型为元组中该序号位置的元素类型；左表达式类型未定时
  结果仍为未定类型；非元组类型、非 `usize` 整数字面量或越界序号均报错。若左表达式类型指向可变的元组
  位置，结果元素类型继承可变性（引用元素除外），使 `.N` 可求位置，见上节“求位置与位置类型”。
- **数组索引 `[]`**：`arr[i]` 要求 `arr` 的表达式原始类型是数组或数组引用（`[T; N]`、`mut [T; N]`、
  `&[T; N]`、`&mut [T; N]` 等），且 `i` 的求值类型为无符号整数类型（`u8`–`u128`、`usize`，未定整数字面量
  按默认规则确定）。结果类型为元素引用 `&E` / `&mut E`（由数组可变性决定，见上节）；`arr` 类型未定时结果
  仍为未定类型；非数组左表达式或非法索引类型报错；索引为整数字面量时在语义阶段检查越界，非字面量索引在代码生成阶段生成运行时边界检查并在越界时调用 `::ranlang::panic`。
- **未定类型**：操作数类型未定的表达式会使相关表达式结果转为未定类型；未定类型不报错。
- **函数体末尾表达式**：使用声明的返回类型作为期望类型，并对表达式原始类型与返回类型做链式匹配；不匹配时
  报错。没有末尾表达式时不检查。

### 语句语义

- **`for` 循环**：可选 `let` 声明注册在 `for` 作用域内；条件表达式的求值类型必须为 `bool`（未定类型时不
  报错）；步进表达式为任意表达式，不要求特定类型；循环体是 `for` 作用域内的嵌套作用域。
- **`while` 循环**：条件表达式的求值类型必须为 `bool`（未定类型时不报错）；循环体是当前作用域内的嵌套
  作用域。
- **`break` / `continue`**：只允许词法上位于循环体内，且不跨越函数声明边界（嵌套函数体内的 `break` /
  `continue` 不能作用于外层循环）；在循环体外报告错误。
- **`return`**：只允许位于函数体内，以当前函数的返回类型作为期望类型求值；`return <expr>;` 对表达式原始
  类型与返回类型做链式匹配，`return;` 将 `()` 与返回类型做链式匹配，不匹配时报错。

## AST 输出

启用 `--verbose-ast` 时，标准输出打印单独一行 `AST` 与 AST 树；AST 树按缩进树输出，每层两个空格。
已被语法规则消费的 token（`fn`、`type`、`enum`、`mod`、`use`、`pub`、圆括号、花括号、冒号、逗号、`=`、`;`、空白、
注释与 eof）不进入语法树；名称与类型以节点属性输出。模块声明与 `use` 声明在前端模块准备阶段解析并展平，输出
的 AST 使用规范路径作为项目名与引用名（例如 `math::add`），不包含模块或 `use` 节点。以下同时列出解析阶段
内部 RST 节点与本工具输出的 AST 节点。

### RST 节点

- `Root`：全局作用域。
- `FunctionDecl [extern ]<调用约定属性>name=<name>`：函数声明；外部函数声明输出 ` extern`。显式指定调用约定
  或名义与有效不同时输出 ` conv=<名义>`，名义与有效不同时再输出 ` abi=<有效>`；默认普通函数不输出约定属性。
  例如 `FunctionDecl name=f`、`FunctionDecl conv=stdcall name=f`、
  `FunctionDecl extern conv=ranlang abi=C name=ext`、`FunctionDecl conv=ranlang abi=C name=pub_f`。
  外部函数声明没有 `Body`。
- `Params`：参数列表。
- `Param name=<name>`：单个参数，其类型由 `Type` 子节点表示。
- `ReturnType`：返回值类型，位于 `Params` 与 `Body` 之间，内部有一个 `Type`；未写 `->` 时同样生成。
- `Body`：块体，用于函数体与 `for` / `while` 循环体。
- `TypeAlias name=<name>`：类型别名声明。
- `EnumDecl name=<name>`：枚举声明，子节点依次为各 `EnumVariant name=<name> value=<ordinal>`；枚举体内不包含其他声明节点。
- `Type name=<type>`：标识符类型节点；带可变性时输出 `Type name=<type> mut`。
- `Type tuple`：元组类型节点，子节点为 `Types`；`()` 输出空的 `Types` 子节点；带可变性时输出
  `Type tuple mut`。
- `Type ptr`、`Type ref`：指针与引用类型节点，各有一个 `Type` 子节点；节点自身带可变性时输出
  `Type ptr mut`、`Type ref mut`。
- `Type array len=<literal>`：数组类型节点，子节点为元素类型 `Type`；`len=` 后输出长度字面量原文；节点自身带
  可变性时额外输出 ` mut`。
- `Type mut`：`let <name>: mut = ...;` 的可变建议节点，无子节点。
- 无子节点的 `Type ref`：`let <name>: & = ...;` 的引用建议节点；带 `Type` 子节点的 `Type ref` 才是引用类型。
- `Type function [conv=<约定>]`：函数项类型节点，子节点依次为参数类型列表 `Types` 与返回类型 `Type`；省略
  返回类型时输出空的返回类型 `Type tuple`；显式指定调用约定时输出 ` conv=<约定>`；节点自身带可变性时输出
  `Type function ... mut`。
- `Types`：逗号分隔的类型列表，用于元组类型与函数项类型的参数列表；单元素元组也包含一个 `Types` 子节点。
- `Let [extern ]name=<name>`：变量声明；外部变量声明在关键字后输出 ` extern`，只有 `Type` 子节点；普通
  变量声明在类型标注、可变建议或引用建议存在时先输出 `Type` 子节点（可变建议为 `Type mut`，引用建议为无子节点的 `Type ref`），随后是初始化表达式子节点。
- `Statement`：语句，子节点为表达式；空语句没有子节点，作用域块作为语句时同样使用该节点。
- `For`：`for` 循环语句；子节点依次为可选的 `Let`、条件表达式、步进表达式与循环体 `Body`。
- `While`：`while` 循环语句；子节点依次为条件表达式与循环体 `Body`。
- `Break`、`Continue`：`break` / `continue` 语句，无子节点。
- `Return`：`return` 语句；存在返回值表达式时有一个表达式子节点，`return;` 无子节点。
- 表达式节点：`Expression identifier name=<name>`、`Expression literal text="<escaped>"`、
  `Expression paren`、`Expression call`、`Callee`、`Args`、`Expression scope`、`Expression if`、`Expression match`、`Expression array`、`Expression []`、
  `Expression enum variant=<path> value=<ordinal>`、`Expression <op>`。
  - 字面量文本中的 `"`、`\`、换行、回车、制表符分别转义为 `\"`、`\\`、`\n`、`\r`、`\t`，其余不可打印
    字节输出为 `\xHH`。
  - `Expression paren` 子节点为 `Args`；`Expression call` 依次包含 `Callee` 与 `Args`；`Args` 空列表
    没有子节点；`Expression scope` 子节点为块内段落单元与可选末尾表达式；`Expression array` 子节点依次为各元素表达式。
  - `Expression <op>` 中一元运算符有一个子节点，二元运算符依次有左、右两个子节点；`Expression sizeof` 的表达式操作数输出表达式子节点，按类型解释的操作数在 AST 中输出 `Type` 子节点；`Expression as` 依次为左表达式与目标 `Type`；`Expression []` 依次为数组表达式与索引表达式。
  - `Expression if` 依次包含条件表达式、then 分支与存在时的 else 分支；`Expression literal` 也用于
    `true` / `false`、`nullptr` 与 `nullchar`。
  - `Expression match` 依次包含被匹配表达式与各 `MatchArm`；每个 `MatchArm` 依次包含 `Pattern name=<pattern>` 与分支表达式，模式为解析后的枚举变体路径或通配符 `_`。

### AST 节点

AST 包含声明、语句与完整表达式树；类型已知的表达式节点首个子节点为推导出的 `Type`，类型未定时不输出该子节点。

- `AstRoot`：AST 根节点，对应全局作用域。
- `FunctionDecl [extern ]<调用约定属性>name=<name>`、`Params`、`Param name=<name>`、`ReturnType`、`Body`：
  函数声明；参数类型与返回类型均解析为语义类型子节点；约定属性格式与 RST 相同；外部函数声明没有 `Body`；
  函数体包含语句与表达式。
- `TypeAlias name=<name>`：类型别名声明，子节点为解析后的右侧类型。
- `EnumDecl name=<name>`：枚举声明，子节点依次为 `EnumVariant name=<name> value=<ordinal>`；`value=` 为解析后的最终序号。
- `Type enum=<name>`：枚举类型引用；带可变性时输出 `Type enum=<name> mut`。
- `Let [extern ]name=<name>`：变量声明；有类型标注、可变建议或引用建议时先输出解析后的 `Type` 子节点（可变建议
  输出带 `mut` 的推断类型，引用建议输出推断出的引用类型），无标注与建议时不输出 `Type`；普通变量声明的初始化表达式随后输出为表达式子节点；
  外部变量声明保留 ` extern` 标记。
- `Statement`：语句节点，子节点为表达式；空语句没有子节点。
- `For`：`for` 循环，子节点依次为可选的 `Let`、带类型的条件表达式、步进表达式与循环体 `Body`。
- `While`：`while` 循环，子节点依次为带类型的条件表达式与循环体 `Body`。
- `Break`、`Continue`：`break` / `continue` 语句，无子节点。
- `Return`：`return` 语句；存在返回值表达式时有一个表达式子节点，`return;` 无子节点。
- `Scope`：嵌套语法块，保存块内声明、语句与末尾表达式；函数体与循环体使用 `Body`。
- `Expression scope`：作用域表达式，包含可选的 `Type` 子节点与 `Scope` 子节点。
- 表达式节点与 RST 对应；若类型已知，首个子节点为 `Type`。类型未定（例如含未定操作数的表达式）时省略
  `Type` 子节点。
  - `Expression if` 依次包含可选 `Type`、条件表达式、then 分支表达式与 else 分支表达式；缺少 `else` 时
    生成一个空的 `Expression scope` 分支节点。
  - `Expression paren` 子节点为 `Args`；`Expression call` 子节点为 `Callee` 与 `Args`；`Expression <op>`
    按运算符有一或两个表达式子节点；`Expression as` 首个子节点为结果目标 `Type`，随后是左表达式。
  - `Expression array` 依次包含可选 `Type` 与各元素表达式子节点。
  - `Expression enum variant=<path> value=<ordinal>` 表示枚举变体值表达式，首个子节点为对应枚举 `Type`。
  - `Expression []` 首个子节点为结果引用 `Type`，随后为数组表达式与索引表达式子节点。
  - `Expression match` 依次包含可选 `Type`、被匹配表达式与各 `MatchArm`；`MatchArm` 依次包含 `Pattern name=<pattern>` 与分支表达式。
  - `Pattern name=<pattern>` 输出解析后的枚举变体路径或通配符 `_`。
- `Type builtin=<name>`：内建类型引用；带可变性时输出 `Type builtin=<name> mut`。
- `Type alias=<name>`：类型别名引用；节点内部记录解析目标，不展开打印；带可变性时输出
  `Type alias=<name> mut`。
- `Type tuple` 与 `Types`：元组类型及其类型列表；`()` 是空的 `Types`；带可变性时输出 `Type tuple mut`。
- `Type function [conv=<约定>]`：函数项类型，子节点依次为参数类型列表 `Types` 与返回类型 `Type`；显式指定
  调用约定或约定不是 `"ranlang"` 时输出 ` conv=<约定>`；带可变性时输出 `Type function ... mut`。
- `Type ptr`、`Type ref`：指针与引用类型，各有一个 `Type` 子节点；带可变性时输出 `Type ptr mut`、
  `Type ref mut`。
- `Type array len=<len>`：数组类型，子节点为元素类型 `Type`；`<len>` 为原字面量文本或推断出的十进制长度；
  带可变性时输出 `Type array len=<len> mut`。

## 后端代码生成

后端在 `ranc` 中实现，负责把语义分析得到的 AST 转换为 `rasm` 汇编文本。生成结果采用栈槽模型：每个函数以
`rbp` 为帧基址，局部变量与临时值分配在 `[rbp - offset]` 槽中，表达式通过槽复制与类型转换完成求值；函数
调用按函数类型中记录的调用约定（`ranlang`、`C`、`stdcall`）安排参数寄存器/栈参数与返回值。当前后端只输出
汇编文本，不直接生成目标文件。

全局常量初值在数据区静态初始化（支持对字面量、算术/位运算/比较/逻辑、`as` 转换等常量表达式求值），其余
全局数据以 `res` 预留零空间；字符串字面量数据追加到输出末尾；嵌套函数体当前尚未在后端生成。
数组索引的索引表达式不是整数字面量时，后端生成运行时边界检查：把零扩展后的索引值与数组静态长度比较，越界时
直接调用外部符号 `ranlang.panic` 并传递消息指针与长度；整数字面量索引已在前端检查，不再生成运行时检查。
后端按表达式类型的默认传递语义执行值复制：`cg_type_default_is_copy` 当前对所有类型返回默认拷贝，
`cg_emit_value_copy`/`cg_emit_dup_resources` 对 `str` 及递归包含 `str` 的复合值在当前函数栈帧中预留对齐的栈空间并深拷贝字节，其余类型按槽字节复制；深拷贝不使用堆分配。编译器不得因类型大小不确定或类型过大而生成隐式内存分配，堆分配必须由程序显式发起。

模块准备阶段已把模块项目展开为规范路径（如 `math::add`），代码生成以规范路径建立全局符号表；输出汇编时
`::` 转为 `.`（生成 `math.add`）；普通 `pub` 函数与 `let` 输出 `.export`，其它 `use` 与类型级可见性不生成
运行期代码，重导出直接指向目标符号。枚举声明
不生成运行期符号，枚举变体表达式按枚举实际大小（1/2/4/8/16 字节）的无符号序号常量生成；枚举变量的赋值、参数传递
与返回值按枚举默认拷贝语义和实际大小复制。根模块的
`main` 是特殊函数：即使未声明为 `pub`，语义阶段也会把 `main` 标记为链接导出；其签名必须为
`fn((usize, *str)) -> i32`，否则前端报 `invalid main signature`；子模块中的同名函数只是普通项目。

`match` 表达式按枚举实际大小读取被匹配值并与各变体序号比较，按分支顺序跳转执行并把分支结果复制到结果槽，`_` 作为默认分支。

## Linux 启动对象与 `init_table`

`src/linux_startup.rasm` 汇编为 `build/ranlang/ranc/src/linux_startup.obj`，安装为 `.install/linux_startup.obj`。
`_start` 读取 Linux 初始栈上的 `argc` 与 `argv`，为每个以 NUL 结尾的参数计算字节长度并构造 ranlang 的 `str`
描述符数组（每个描述符为 `usize len` 与 `*u8 ptr`）。启动代码显式位于 `.section code`，在调用 `main` 前
遍历加载型只读 `init_table` 段：通过 `.extern __init_table_start, __init_table_end` 取得段起止地址，按 8 字节
一项读取函数地址，遇 0 停止，否则调用该 `fn();` 函数后前进 8 字节继续；随后以 `(argc, 描述符数组指针)`
调用导出的 `main`，最后用 `main` 的返回值执行 Linux `exit` 系统调用。
启动对象同时导出 `ranlang.panic(ptr, len)`，目前由 `rasm` 实现：把给定字节写入标准错误并以状态 1 退出；后端生成的
运行时越界检查直接调用该符号。启动代码还在 `data` 段保存初始栈上的 `envp` 指针，并导出
`ranlang.environ()` 返回该环境变量指针数组，供需要调用 `std.process.run_shell` 等接口的 ranlang 程序使用。

`ranc` 为每个需要运行的全局初始化生成位于 `code` 输入段的 `fn();` 函数，并在 `init_table` 输入段按确定顺序
输出 `.u64 <初始化函数符号>` 条目（由标准 `R_X86_64_64` 重定位回填最终地址）；生成的汇编显式写
`.section code`/`.section init_table`，且 `init_table` 输入段不写结束 0。多个对象的 `init_table` 输入段由链接
脚本的同一输出块按输入顺序拼接，`trailer 8 0` 在所有条目之后追加唯一的 8 字节 0 结束项；
`start_symbol __init_table_start` 与 `end_symbol __init_table_end` 导出段边界。没有初始化函数时可执行文件的
`init_table` 仍包含单个 0。

将 `ranc` 生成的汇编链接为 Linux ELF 时必须提供显式链接脚本（包含项目约定的 `code`/`rodata`/`data`/`reserve`
输出块与上述 `init_table` 输出块）；ranlang 程序统一使用语言提供的默认链接脚本 `.install/ranlang.rld`，并同时链接该启动对象；例如：

```sh
./.install/rasm prog.rasm prog.obj
./.install/rld elf --script ./.install/ranlang.rld prog ./.install/linux_startup.obj prog.obj
```

## 模块划分

- `src/ranc.rasm`：入口、命令行参数（含 `--verbose-ast`、`-o`、`--export-tree`、`--export-rasmh` 与 `--import-tree`）、文件读取、输出写入与 libran/后端调用流程。
- `src/output.rasm`：输出缓冲、缩进、错误诊断格式化与退出。
- `src/print.rasm`：AST 打印。
- `src/export_tree.rasm`：导出 AST 的筛选与转换、自包含序列化（节点、token 与字符串数据）、导入时的节点/索引/文本重映射和 AST 根节点合并，以及 `--export-rasmh` 的 `.extern` 头文件生成。
- `src/codegen.rasm`：后端入口 `generate_program`、全局符号收集与数据/字符串输出、字面量编码、全局常量求值与 `init_table` 初始化项生成。
- `src/cg_*.rasmh`：后端共享状态、汇编文本输出、类型布局、栈槽/符号表、表达式、运算符、语句、函数与调用约定代码生成辅助。
- `src/linux_startup.rasm`：Linux ELF 启动代码，生成并安装 `linux_startup.obj`。

## 构建与测试

```sh
./.install/rmake ranlang
./.install/rmake ranlang install
./.install/rmake ranlang test
```

- 从仓库根目录由 `ranlang/Makefile` 引入 `ranlang/libran/Makefile` 与 `ranlang/ranc/Makefile` 构建。
- `libran` 产物为 `build/ranlang/libran/libran.ranlib`，安装为 `.install/libran.ranlib`。
- `ranc` 产物为 `build/ranlang/ranc/ranc`，安装为 `.install/ranc`。
- `linux_startup` 产物为 `build/ranlang/ranc/src/linux_startup.obj`，安装为 `.install/linux_startup.obj`。
- ranlang 默认链接脚本源文件为 `ranlang/ranlang.rld`，构建产物为 `build/ranlang/ranlang.rld`，安装为 `.install/ranlang.rld`；`ranc`、`texted`、`rmake`、ranlang 测试程序与其它 ranlang 可执行文件统一使用它。
- 测试用例与期望输出位于 `tests/`。
- `tests/run.sh` 除比对 AST 期望输出外，还对全部正例运行后端生成 `rasm` 并用 `.install/rasm` 汇编验证，并检查 `-o` 与 `--output` 输出一致且非 verbose 运行时标准输出为空。

## EBNF 文法

采用 ISO/IEC 14977 EBNF 记法：`=` 为定义，`;` 结束，`|` 选择，`[ ... ]` 可选，`{ ... }` 重复零次或
多次，`( ... )` 分组，`"..."` 为终结符，`(* ... *)` 为注释，`? ... ?` 为特殊序列。

关键字（包括 `true`、`false`、`if`、`else`、`match`、`mut`、`nullptr`、`nullchar`、`sizeof`、`return`）在词法阶段均为 `Identifier`，由语法上下文识别。空白与注释作为
trivia 可出现在任意两个 token 之间，但多字符运算符的字符之间不能有 trivia；注释与空白不进入语法结构。
裸作用域块在块项位置始终按 `ScopeStatement` 处理，即使位于块末尾。

### 词法产生式

```ebnf
Identifier = ( Letter | "_" ) { Letter | Digit | "_" } ;
Letter     = ? ASCII 字母 A-Z 或 a-z ? ;
Digit      = ? ASCII 数字 0-9 ? ;

Whitespace = ? 一个或多个 ASCII 0x09–0x0D 或 0x20 ? ;
Comment    = LineComment | BlockComment ;
LineComment  = "//" { ? 除 LF 外的任意字节 ? } ;
BlockComment = "/*" { Comment | ? 非 "/*" 或 "*/" 起始的字节 ? } "*/" ;

Literal = Number | StringLiteral | RawStringLiteral | CharLiteral ;

Number        = DecimalNumber | HexNumber | BinaryNumber | OctalNumber ;
DecimalNumber = Digit { Digit } [ Suffix ] ;
HexNumber     = "0" ( "x" | "X" ) HexDigit { HexDigit } [ Suffix ] ;
BinaryNumber  = "0" ( "b" | "B" ) BinaryDigit { BinaryDigit } [ Suffix ] ;
OctalNumber   = "0" ( "o" | "O" ) OctalDigit { OctalDigit } [ Suffix ] ;
Suffix        = ( Letter | "_" ) { Letter | Digit | "_" } ;
HexDigit      = ? ASCII 0-9、a-f 或 A-F ? ;
BinaryDigit   = "0" | "1" ;
OctalDigit    = "0" | "1" | "2" | "3" | "4" | "5" | "6" | "7" ;

StringLiteral    = '"' { StringChar | Escape } '"' ;
StringChar       = ? 除双引号、反斜杠与 LF 外的字节 ? ;
Escape           = ? 反斜杠后接 \、双引号、单引号、n、r、t、0 之一，或反斜杠后接 x 与两个十六进制数字 ? ;
RawStringLiteral = ? 至少一个 "#"，接双引号，接任意内容，再接双引号与相同数量的 "#" ? ;
CharLiteral      = "'" ( CharChar | Escape ) "'" ;
CharChar         = ? 除单引号、反斜杠、LF 以及 0x80 以上字节外的单个字节 ? ;
```

### 语法产生式

```ebnf
Program = { Declaration } ;

Declaration = ModuleDeclaration | UseDeclaration | ItemDeclaration ;

ModuleDeclaration = [ Visibility ] "mod" Identifier ( ";" | "{" { Declaration } "}" ) ;
UseDeclaration    = [ Visibility ] "use" UseTree ";" ;
UseTree           = UsePath [ "as" ( Identifier | "_" ) ]
                  | UsePath "::" "*"
                  | UsePath "::" "{" [ UseTree { "," UseTree } [ "," ] ] "}"
                  | "{" [ UseTree { "," UseTree } [ "," ] ] "}" ;
UsePath           = Path ;
Visibility        = "pub" [ "(" ( "self" | "super" | "in" Path ) ")" ] ;

ItemDeclaration = [ Visibility ] Item ;
Item = FunctionDeclaration
     | ExportFunctionDeclaration
     | ExternFunctionDeclaration
     | TypeAliasDeclaration
     | EnumDeclaration
     | LetDeclaration
     | ExternLetDeclaration ;

EnumDeclaration = "enum" Identifier "{" [ EnumVariant { "," EnumVariant } [ "," ] ] "}" ;
EnumVariant     = Identifier [ "=" Number ] ; (* 变体不携带载荷；Number 为 0..=u128 最大值的整数字面量，枚举内不允许再声明 enum *)

FunctionDeclaration       = "fn" [ CallingConvention ] Identifier "(" ParameterList ")" [ "->" Type ] Block ;
ExternFunctionDeclaration = "extern" "fn" [ CallingConvention ] Identifier "(" ParameterList ")" [ "->" Type ] ";" ;
CallingConvention         = StringLiteral ; (* 仅 "ranlang"、"C"、"stdcall" *)
TypeAliasDeclaration      = "type" Identifier "=" Type ";" ;
LetDeclaration            = "let" Identifier [ ":" LetType ] "=" Expression ";" ;
LetType                   = Type | "mut" | "&" ; (* 仅当 mut 或 & 后直接跟 "=" 时按建议解析 *)
ExternLetDeclaration      = "extern" "let" Identifier ":" Type ";" ;

ParameterList = [ Parameter { "," Parameter } [ "," ] ] ;
Parameter     = Identifier ":" Type ;
Type          = [ "mut" ] TypeCore ;
TypeCore      = Path | "*" Type | "&" Type | "(" [ TypeList ] ")" | FunctionType
              | "[" Type ";" Literal "]" ;
FunctionType  = "fn" [ CallingConvention ] "(" [ TypeList ] ")" [ "->" Type ] ;
Path          = "::"? Segment { "::" Segment } ;
Segment       = Identifier | "self" | "super" ;
TypeList      = Type { "," Type } [ "," ] ;

Block       = "{" { BlockItem } [ Expression ] "}" ;
BlockItem   = Declaration | Statement | ForStatement | WhileStatement
            | BreakStatement | ContinueStatement | ReturnStatement | ScopeStatement ;
Statement   = Expression ";" | ";" ;
ForStatement      = "for" [ LetDeclaration ] Expression ";" Expression Block ;
WhileStatement    = "while" Expression Block ;
BreakStatement    = "break" ";" ;
ContinueStatement = "continue" ";" ;
ReturnStatement  = "return" [ Expression ] ";" ;
ScopeStatement = ScopeExpression [ ";" ] ;

Expression = AssignmentExpression ;

AssignmentExpression     = LogicalOrExpression [ "=" AssignmentExpression ] ;
LogicalOrExpression      = LogicalAndExpression { "||" LogicalAndExpression } ;
LogicalAndExpression     = ComparisonExpression { "&&" ComparisonExpression } ;
ComparisonExpression     = BitOrExpression [ ComparisonOperator BitOrExpression ] ;
ComparisonOperator       = "==" | "!=" | "<" | ">" | "<=" | ">=" ;
BitOrExpression          = BitXorExpression { "|" BitXorExpression } ;
BitXorExpression         = BitAndExpression { "^" BitAndExpression } ;
BitAndExpression         = ShiftExpression { "&" ShiftExpression } ;
ShiftExpression          = AdditiveExpression { ( "<<" | ">>" ) AdditiveExpression } ;
AdditiveExpression       = MultiplicativeExpression { ( "+" | "-" ) MultiplicativeExpression } ;
MultiplicativeExpression = CastExpression { ( "*" | "/" | "%" ) CastExpression } ;
CastExpression           = UnaryExpression { "as" Type } ;
UnaryExpression          = ( "-" | "+" | "!" | "~" | "*" | "&" | "sizeof" ) UnaryExpression | PostfixExpression ;
PostfixExpression        = PrimaryExpression
                           { "(" ArgumentList ")" | "." PrimaryExpression | "[" Expression "]" } ;
ArgumentList             = [ Expression { "," Expression } [ "," ] ] ;

PrimaryExpression       = ExpressionItem | ParenthesizedExpression | ScopeExpression | IfExpression
                        | ArrayExpression | MatchExpression ;
ExpressionItem          = Path | Literal | BooleanLiteral ;
BooleanLiteral          = "true" | "false" ;
ParenthesizedExpression = "(" ArgumentList ")" ;
ScopeExpression         = Block ;
IfExpression            = "if" Expression Block [ "else" Block ] ;
ArrayExpression         = "[" [ Expression { "," Expression } [ "," ] ] "]" ;
MatchExpression         = "match" Expression "{" { MatchArm } "}" ;
MatchArm                = ( Path | "_" ) "=>" Expression [ "," ] ;
```

`ForStatement` 中的可选 `LetDeclaration` 自带结尾 `;`，因此写作 `for let i = 0; cond; step { ... }`；
省略 `let` 时写作 `for cond; step { ... }`。`Block` 作为循环体时在 RST / AST 中表示为 `Body` 节点。
`let <name>: mut = <expr>;` 中的 `: mut` 是可变建议，`let <name>: & = <expr>;` 中的 `: &` 是引用建议：
当 `mut` 或 `&` 后第一个非 trivia token 是 `=` 时不按 `Type` 解析，否则仍按普通 `Type` 解析（例如
`let x: mut i32 = ...;`、`let x: &i32 = ...;`）。

`mut` 只能修饰基础/元组类型或指针类型；引用类型自身不可为 `mut`（对 `&T` 或解析后为引用的别名使用
`mut` 非法），但引用内部的 `T` 可以带 `mut`（即 EBNF 中的 `&mut T`）。语法阶段每个 `Type` 前缀最多
出现一个 `mut`（嵌套 `Type` 可各自带一个）；`mut` 的语义合法性（重复 `mut`、引用不可 `mut` 等）在
语义分析阶段检查。

数组类型 `[T; N]` 中的 `N` 必须是整数字面量，语义阶段按 `usize` 字面量解析（允许无后缀、`usize` 后缀与
十六/二/八进制，其它后缀或非法字面量报错）；数组类型等价同时比较元素类型与长度。
