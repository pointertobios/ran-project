# rmake

`rmake` 是 ran-project 的轻量 Makefile 构建工具，使用 ranlang 编写（源码位于 `rmake/` 目录下的多个模块）。它模仿 GNU make
的常用行为，只覆盖本项目构建所需的功能；配方行不强制使用制表符缩进，空格缩进即可。

## 模块结构

- `std.ran`：标准库 `extern` 声明与 `Buf` 布局。
- `ranlang.ran`：启动对象导出的 `ranlang.environ` 声明。
- `types.ran`：`Slice`、记录类型、`NodeState` 枚举与 `State` 元组类型别名。
- `base.ran`：错误输出、静态切片、字节/路径与行切分工具。
- `buffers.ran`：`Buf` 初始化、扩容与追加操作。
- `state.ran`：`State` 访问器、竞技场分配与规范化路径。
- `records.ran`：变量/规则/配方/节点/文件/子项目等类型化记录列表访问。
- `variables.ran`：变量表、变量展开与内建 `RMAKE_PROJECT_DIR`。
- `context.ran`：工作目录切换与文件上下文。
- `rules.ran`：规则查找、模式匹配、依赖主干替换与节点创建。
- `parse.ran`：Makefile 读取、`include`/`subproject` 与行解析。
- `build.ran`：节点构建、时间戳比较、配方执行与子项目重定向。
- `rmake.ran`：模块声明与入口，状态通过局部 `State` 与 `&mut State` 传递。

## 构建

构建时由 `ranc` 把 `rmake.ran` 及其模块编译为 `build/rmake/rmake.rasm`，再由 `rasm` 汇编为
`build/rmake/rmake.obj`，最后使用 ranlang 默认链接脚本 `build/ranlang/ranlang.rld`（安装为
`.install/ranlang.rld`），与 `build/ranlang/ranc/src/linux_startup.obj` 及 `build/std/std.ranlib` 一起
由 `rld elf --script <script>` 链接成 `build/rmake/rmake`，`install` 目标复制为 `.install/rmake`。
执行配方时通过启动对象导出的 `ranlang.environ` 取得当前进程环境变量并传给 `std.process.run_shell`。
运行时状态集中在 `new_state()` 创建的局部 `State`（以元组和类型别名代替结构体），不使用全局可变变量；
记录列表使用 `std.buf` 动态存储并由 `records.ran` 提供类型化访问器。

## 使用

```sh
./.install/rmake [target...]
```

- 默认读取当前目录的 `Makefile`；未指定目标时构建第一个非特殊规则目标。
- 若第一个目标匹配 `subproject <target_name>: <path>` 声明的子项目名，则切换到当前 Makefile 目录下
  规范化后的 `<path>` 目录，读取其中的 `Makefile`，并把剩余参数作为子 Makefile 的目标；没有剩余参数时
  构建其默认目标。子 Makefile 中可继续声明 `subproject`。
- 每条配方行在执行前打印到 stdout（以 `@` 开头的行静默执行），然后经 `/bin/sh -c` 执行；命令返回非零
  时立即停止。
- 成功退出 0；解析、依赖或配方执行失败时向 stderr 输出 `rmake: error` 并退出 1。

## Makefile 子集

### 词法与规则

- 注释：整行以 `#` 开头（忽略前导空白）；空行忽略。
- 规则：`target: prereq...`，每条规则单个目标；目标与依赖中的变量在解析时展开。
- 模式规则：目标中的 `%` 匹配主干，依赖中的 `%` 替换为同一主干，例如 `build/%.obj: src/%.rasm`。
- 配方行：任何以空格或制表符开头的非空行视为当前规则的配方，行首空白会被去掉。
- `.PHONY: target...`：声明伪目标；伪目标总是执行配方并触发依赖它的目标重建。

### 子项目与 include

- `subproject <target_name>: <path>`：声明命令行目标到子目录的重定向；名称与路径不能包含空白。
- `include <path>...`：按当前 Makefile 目录读取一个或多个文件并解析。
  - 每个被包含文件使用自身所在目录作为文件上下文，规则与配方绑定到该目录。
  - 路径支持变量展开，可在被包含文件中继续 `include`；变量在各 Makefile 间共享。
  - 跨文件目标查找：当前文件优先按规则所在文件匹配目标，未命中时按解析顺序搜索其它已加载 Makefile；
    命中的目标在规则所属文件目录中检查时间戳并执行配方。

### 变量

| 写法 | 行为 |
| --- | --- |
| `NAME = value` | 使用时展开 |
| `NAME += value` | 追加，以空格分隔 |
| `NAME ?= value` | 未定义时才设置 |
| `NAME := value` | 解析时立即展开 |

- 变量引用使用 `$(NAME)` 或 `${NAME}`；`$$` 表示字面 `$`；支持递归展开，最大深度 32。
- 内建变量 `RMAKE_PROJECT_DIR`：根 Makefile 所在目录相对当前文件目录的路径。根目录为 `.`，子目录按
  层数为 `..`、`../..` 等，并在切换文件上下文时更新。

### 自动变量与时间戳

- 自动变量：`$@` 目标、`$<` 第一个依赖、`$^` 全部依赖、`$*` 模式主干。
- 时间戳比较使用 mtime 的秒与纳秒；目标不存在、任一依赖更新/时间戳更新、或依赖为伪目标时重建目标。
