# std

`std` 是 ran-project 标准库，使用点分命名空间组织模块。

## 构建标准库 ranlib

标准库构建时会生成单个 `ROBJ` 库文件 `build/std/std.ranlib`，并复制安装为
`.install/std.ranlib`。其它程序链接标准库时直接传入 `std.ranlib`，不需要逐个列出 std 对象；
`rld elf`/`rld raw` 会按符号 `size` 剔除未使用的库符号。

```sh
mkdir -p build/std/src/core build/std/src/io build/std/src/mem
./.install/rasm std/src/io/file.rasm build/std/src/io/file.obj
./.install/rasm std/src/core/allocate.rasm build/std/src/core/allocate.obj
./.install/rasm std/src/mem/allocate.rasm build/std/src/mem/allocate.obj
./.install/rasm std/src/io/file_buf.rasm build/std/src/io/file_buf.obj
./.install/rasm std/src/io/stdio.rasm build/std/src/io/stdio.obj
./.install/rasm std/src/core/mem.rasm build/std/src/core/mem.obj
./.install/rasm std/src/mem/copy.rasm build/std/src/mem/copy.obj
./.install/rasm std/src/mem/compare.rasm build/std/src/mem/compare.obj
./.install/rasm std/src/mem/fill.rasm build/std/src/mem/fill.obj
./.install/rasm std/src/core/buf.rasm build/std/src/core/buf.obj
./.install/rasm std/src/buf.rasm build/std/src/buf.obj
./.install/rasm std/src/core/parse.rasm build/std/src/core/parse.obj
./.install/rasm std/src/parse.rasm build/std/src/parse.obj
./.install/rasm std/src/core/text.rasm build/std/src/core/text.obj
./.install/rasm std/src/text.rasm build/std/src/text.obj
./.install/rasm std/src/core/unicode.rasm build/std/src/core/unicode.obj
./.install/rasm std/src/unicode.rasm build/std/src/unicode.obj
./.install/rasm std/src/process.rasm build/std/src/process.obj
./.install/rld ranlib build/std/std.ranlib \
    build/std/src/io/file.obj build/std/src/core/allocate.obj build/std/src/mem/allocate.obj \
    build/std/src/io/file_buf.obj build/std/src/io/stdio.obj build/std/src/core/mem.obj \
    build/std/src/mem/copy.obj build/std/src/mem/compare.obj build/std/src/mem/fill.obj \
    build/std/src/core/buf.obj build/std/src/buf.obj build/std/src/core/parse.obj \
    build/std/src/parse.obj build/std/src/core/text.obj build/std/src/text.obj \
    build/std/src/core/unicode.obj build/std/src/unicode.obj build/std/src/process.obj
cp build/std/std.ranlib .install/std.ranlib
```

`std.ranlib` 是单个 `ROBJ` 对象，因此各 std 模块的导出符号名（包括本地符号）必须跨模块唯一；
内部标签需带模块前缀，避免 `rld ranlib` 因同名符号拒绝合并。

## 命名空间与平台约定

- `core`（`std.core`）：实现不依赖任何平台和操作系统的库与共享定义。
- 不依赖平台的功能必须在 `std.core` 中实现；非 core 命名空间可提供薄包装，不适合直接使用的危险操作不得提供非 core 包装。
- 传递一段内存时始终传入 `ptr` 和 `len` 两个参数，不使用首尾指针（start/end）。
- 禁止 C 式字符串：所有字符串都必须显式携带长度（汇编期常量或运行时计算值），接口统一使用 `ptr` 与 `len`，不提供依赖终止符的字符串接口。
- `std` 下的其余命名空间可以依赖操作系统。
- 源码位于 `src/`，对外 `.extern` 声明位于 `include/std/`。
- 直接依赖指定操作系统的源码文件必须使用 `.linux.rasm` / `.linux.rasmh` 后缀（例如 `src/io/file.linux.rasmh`）。
- 其它程序不能直接 include、汇编或调用平台实现文件，必须通过跨平台实现文件间接调用和 include。例如程序只使用 `src/io/file.rasm`，由它 include `src/io/file.linux.rasmh`。
- 直接被汇编的源码使用 `.rasm` 后缀，被 `.include` 的共享源码使用 `.rasmh` 后缀。

## 对外头文件

- `include/std/io/file.rasmh`：向外部提供 `std.io.file.*` 的 `.extern` 声明
- `include/std/core/allocate.rasmh`：向外部提供 `std.core.allocate.*` 的 `.extern` 声明
- `include/std/mem/allocate.rasmh`：向外部提供 `std.mem.*` 的 `.extern` 声明
- `include/std/core/defs.rasmh`：平台无关常量定义（同时作为 std.core 对外头文件）
- `include/std/core/mem.rasmh`、`include/std/mem/copy.rasmh`、`include/std/mem/compare.rasmh`、`include/std/mem/fill.rasmh`：`std.core.mem.*` / `std.mem.copy` / `std.mem.compare` / `std.mem.fill` 声明
- `include/std/core/buf.rasmh`、`include/std/buf.rasmh`：`std.core.buf.*` / `std.buf.*` 声明与缓冲区布局常量
- `include/std/core/parse.rasmh`、`include/std/parse.rasmh`：`std.core.parse.*` / `std.parse.*` 声明
- `include/std/core/text.rasmh`、`include/std/text.rasmh`：`std.core.text.*` / `std.text.*` 声明
- `include/std/core/unicode.rasmh`、`include/std/unicode.rasmh`：`std.core.unicode.*` / `std.unicode.*` 声明
- `include/std/io/stdio.rasmh`：`std.io.*` 标准输入输出包装声明与描述符常量
- `include/std/process.rasmh`：`std.process.*` 声明
- 外部程序汇编时使用 `--include-dir std/include`，例如 `.include "std/io/file.rasmh"`
- 平台实现文件不得放入 `include/`

## 当前模块

### std.core

- `include/std/core/defs.rasmh`：平台无关状态常量 `STD_OK = 0`、`STD_ERR = -1`、`STD_EOF = -2`、`STD_TOO_LONG = -3`，供外部 include

### std.io.file

跨平台文件读写库；模块 `src/io/file.rasm` 汇编后进入 `std.ranlib`（动态 `std.buf` 版本另由 `src/io/file_buf.rasm` 提供），其它程序链接标准库时直接链接 `.install/std.ranlib`，不得直接使用 `src/io/file.linux.rasmh`。

- `src/io/file.rasm`：跨平台接口与通用读写封装
- `src/io/file.linux.rasmh`：Linux 系统调用实现，仅由 `file.rasm` include

接口（未特别说明时失败返回 `STD_ERR`）：

- 所有 `path` 参数均以 `rdi=path, rsi=path_len` 传入，长度显式给出，不依赖终止符。

- `std.io.file.open_read(rdi=path, rsi=path_len)` -> `rax=fd`
- `std.io.file.open_write(rdi=path, rsi=path_len)` -> `rax=fd`（创建或截断，权限 `0644`）
- `std.io.file.close(rdi=fd)` -> `rax=0`
- `std.io.file.read_fd(rdi=fd, rsi=buf, rdx=count)` -> `rax=字节数`
- `std.io.file.write_all_fd(rdi=fd, rsi=buf, rdx=len)` -> `rax=0`
- `std.io.file.read_file(rdi=path, rsi=path_len, rdx=buf, rcx=capacity)` -> `rax=字节数`；文件超过容量返回 `STD_ERR`
- `std.io.file.write_file(rdi=path, rsi=path_len, rdx=buf, rcx=len)` -> `rax=0`
- `std.io.file.read_all(rdi=path, rsi=path_len, rdx=buf, rcx=len)` -> `rax=字节数`：与 `read_file` 相同
- `std.io.file.read_all_fd(rdi=fd, rsi=buf, rdx=len)` -> `rax=字节数` 或 `STD_ERR`：读到 EOF，不关闭 fd；容量不足返回失败
- `std.io.file.read_line_fd(rdi=fd, rsi=buf, rdx=len)` -> `rax=字节数` / `STD_EOF` / `STD_TOO_LONG` / `STD_ERR`：读取一行，去掉行尾 LF 及紧邻的 CR；不追加终止符；超长时排空当前行并返回 `STD_TOO_LONG`

- `src/io/file_buf.rasm`：基于 `std.buf` 的动态读取函数
- `std.io.file.read_all_buf(rdi=path, rsi=path_len, rdx=buf)` -> `rax=字节数` 或 `STD_ERR`：读取整个文件并按需扩展 `std.buf`，成功时覆盖 `buf` 内容
- `std.io.file.read_all_fd_buf(rdi=fd, rsi=buf)` -> 同上，不关闭 fd
- `std.io.file.read_line_buf(rdi=fd, rsi=buf)` -> `rax=字节数` / `STD_EOF` / `STD_ERR`：读取一行到 `std.buf`，去掉行尾 LF 及紧邻 CR
- `_buf` 接口由 `src/io/file_buf.rasm` 提供（构建 `std.ranlib` 时需同时汇编其依赖 `src/io/file.rasm`、`src/buf.rasm`、`src/core/buf.rasm`、`src/core/allocate.rasm`、`src/core/mem.rasm`、`src/mem/allocate.rasm`）；其它程序链接 `.install/std.ranlib` 即可

### std.core.allocate

平台无关内存分配算法：按地址排序的块链表、首次适配、块拆分与空闲块合并；默认分配数据区 16 字节对齐，`aligned_allocate` 支持指定 2 的幂对齐。

- `src/core/allocate.rasm`：核心分配算法实现
- `std.core.allocate.init()` -> `rax=0`：清空分配器状态
- `std.core.allocate.add_region(rdi=base, rsi=size)` -> `rax=0` 或 `STD_ERR`：将内存区域加入分配器（基址向上对齐 16 字节、长度向下对齐 16 字节）
- `std.core.allocate.allocate(rdi=size)` -> `rax=指针` 或 `0`：按 16 字节对齐分配
- `std.core.allocate.aligned_allocate(rdi=size, rsi=alignment)` -> `rax=指针` 或 `0`：alignment 必须为 2 的幂，小于 16 按 16 处理
- `std.core.allocate.deallocate(rdi=ptr)` -> `rax=0` 或 `STD_ERR`：释放块并合并相邻空闲块，释放的内存可被后续 `allocate` 复用；空指针或已释放块返回 `STD_ERR`

### std.mem

操作系统页分配及对 `std.core.allocate` 的跨平台包装；`src/mem/allocate.rasm` include `src/mem/allocate.linux.rasmh`，与 `src/core/allocate.rasm` 一起汇编进入 `std.ranlib`；其它程序链接 `.install/std.ranlib` 即可使用这些接口。

- `src/mem/allocate.rasm`：跨平台页分配与堆包装
- `src/mem/allocate.linux.rasmh`：Linux `mmap` / `munmap` 页分配实现
- `std.mem.page.allocate(rdi=size)` -> `rax=页对齐地址` 或 `0`
- `std.mem.page.deallocate(rdi=ptr, rsi=size)` -> `rax=0` 或 `STD_ERR`
- `std.mem.allocate(rdi=size)` -> `rax=指针` 或 `0`：按 16 字节对齐，按需通过页分配扩展区域后调用 `std.core.allocate`
- `std.mem.aligned_allocate(rdi=size, rsi=alignment)` -> `rax=指针` 或 `0`：按指定 2 的幂对齐，按需通过页分配扩展区域后调用 `std.core.allocate.aligned_allocate`
- `std.mem.deallocate(rdi=ptr)` -> `rax=0` 或 `STD_ERR`

### std.io

标准输入输出包装，依赖 `std.io.file` 与系统调用实现；`src/io/stdio.rasm` 与 `src/io/file.rasm` 汇编进入 `std.ranlib`，其它程序链接 `.install/std.ranlib` 即可。

- `include/std/io/stdio.rasmh`：描述符常量 `STDIN_FD = 0`、`STDOUT_FD = 1`、`STDERR_FD = 2`
- `src/io/stdio.rasm`：标准输入输出包装
- `std.io.read_stdin(rdi=buf, rsi=len)` -> `rax=字节数` 或 `STD_ERR`
- `std.io.write_stdout(rdi=buf, rsi=len)` -> `rax=0` 或 `STD_ERR`
- `std.io.write_stderr(rdi=buf, rsi=len)` -> `rax=0` 或 `STD_ERR`
- `std.io.write_line_stdout(rdi=buf, rsi=len)` -> `rax=0` 或 `STD_ERR`：写入内容后再写入换行

### std.core.mem / std.mem

平台无关内存操作；`src/mem/copy.rasm`、`src/mem/compare.rasm`、`src/mem/fill.rasm` 提供非 core 包装。

- `src/core/mem.rasm`：核心实现
- `src/mem/copy.rasm`、`src/mem/compare.rasm`、`src/mem/fill.rasm`：非 core 包装
- `std.core.mem.copy` / `std.mem.copy(rdi=dst, rsi=src, rdx=len)` -> `rax=0`：根据源和目标地址自动选择正向或反向复制，支持重叠区域（memmove 语义）
- `std.core.mem.compare` / `std.mem.compare(rdi=a, rsi=b, rdx=len)` -> `rax=-1/0/1`：按无符号字节比较，小于/等于/大于分别返回 -1/0/1；返回时保留原 `rdi` / `rsi`
- `std.core.mem.fill` / `std.mem.fill(rdi=dst, rsi=len, rdx=value)` -> `rax=0`：将低 8 位填充到目标区域

### std.core.buf / std.buf

动态字节缓冲区。缓冲区结构占 24 字节，字段偏移由 `include/std/core/buf.rasmh` 提供：`STD_BUF_OFF_PTR = 0`、`STD_BUF_OFF_LEN = 8`、`STD_BUF_OFF_CAP = 16`、`STD_BUF_SIZE = 24`。

- `src/core/buf.rasm`：平台无关缓冲区算法，使用 `std.core.allocate` 获取存储
- `src/buf.rasm`：非 core 包装，使用 `std.mem.allocate` 按需通过页扩展堆
- `std.core.buf.*` / `std.buf.*` 提供相同接口：
  - `init(rdi=buf)` -> `rax=0`
  - `free(rdi=buf)` -> `rax=0` 或 `STD_ERR`：释放存储并清空结构，空缓冲区可重复释放
  - `reserve(rdi=buf, rsi=capacity)` -> `rax=0` 或 `STD_ERR`：确保容量不少于 `capacity`，按倍增扩容
  - `resize(rdi=buf, rsi=new_len)` -> `rax=0` 或 `STD_ERR`：调整长度；扩容部分内容不保证初始化
  - `append(rdi=buf, rsi=src, rdx=len)` -> `rax=0` 或 `STD_ERR`
  - `insert(rdi=buf, rsi=offset, rdx=src, rcx=len)` -> `rax=0` 或 `STD_ERR`
  - `delete(rdi=buf, rsi=offset, rdx=count)` -> `rax=0` 或 `STD_ERR`
  - `swap(rdi=a, rsi=b)` -> `rax=0`：交换两个缓冲区的 `ptr`、`len`、`cap` 字段，不复制或释放存储
- `std.core.buf.next_capacity(rdi=buf, rsi=required)` -> 新容量或 `0`
- `std.core.buf.install(rdi=buf, rsi=newptr, rdx=newcap)` -> `rax=0` 或 `STD_ERR`：安装新存储并迁移旧内容
- `src` 指向外部内存；`offset` 必须在 `[0, len]` 内，删除范围不得越界
- `std.buf` 的依赖模块 `src/core/allocate.rasm`、`src/core/mem.rasm`、`src/core/buf.rasm`、`src/mem/allocate.rasm`、`src/buf.rasm` 均汇编进入 `std.ranlib`；其它程序链接 `.install/std.ranlib` 即可

### std.core.parse / std.parse

平台无关整数解析与进制转换；提供 2/8/10/16 进制各自独立的函数版本，不处理进制前缀。

- `src/core/parse.rasm`：核心实现
- `src/parse.rasm`：非 core 包装
- 解析接口：`std.core.parse.*` / `std.parse.*`
  - `u32_bin` / `u32_oct` / `u32_dec` / `u32_hex(rdi=ptr, rsi=len)` -> `rax=value`，`rdx=已消费字节数`；失败时 `rdx=0`
  - `u64_bin` / `u64_oct` / `u64_dec` / `u64_hex(rdi=ptr, rsi=len)` -> 同上，溢出时失败
  - `u32` / `u64` 保留为十进制兼容入口，等价于 `u32_dec` / `u64_dec`
  - 只解析对应进制数字，不跳过空白，遇到非当前进制数字即停止；至少消费 1 个数字，否则失败
- 格式化接口：`std.core.parse.*` / `std.parse.*`
  - `u64_to_bin` / `u64_to_oct` / `u64_to_dec` / `u64_to_hex(rdi=value, rsi=buf, rdx=len)` -> `rax=写入字节数` 或 `STD_ERR`
  - 十六进制输出使用小写 `a-f`；不追加终止符；长度不足时不写入并返回 `STD_ERR`

### std.core.text / std.text

平台无关文本操作。

- `src/core/text.rasm`：核心实现
- `src/text.rasm`：非 core 包装
- `std.core.text.count_lines` / `std.text.count_lines(rdi=ptr, rsi=len)` -> `rax=行数`（换行符数量 + 1）
- `std.core.text.find_line` / `std.text.find_line(rdi=ptr, rsi=len, rdx=line)` -> `rax=行首指针`，`rdx=该行长度`；行不存在时 `rax=0, rdx=0`
- `std.core.text.trim` / `std.text.trim(rdi=ptr, rsi=len)` -> `rax=裁剪后起始指针`，`rdx=裁剪后长度`；裁剪两端 ASCII 空白（0x09–0x0d、0x20）
- `std.core.text.equals` / `std.text.equals(rdi=a, rsi=a_len, rdx=b, rcx=b_len)` -> `rax=1/0`：按字节比较两个字符串是否完全相等
- `std.core.text.starts_with` / `std.text.starts_with(rdi=text, rsi=text_len, rdx=prefix, rcx=prefix_len)` -> `rax=1/0`：判断 `prefix` 是否为 `text` 的前缀
- `std.core.text.skip_ws` / `std.text.skip_ws(rdi=ptr, rsi=len)` -> `rax=跳过后起始指针`，`rdx=剩余长度`：跳过前导空白（0x20、0x09、0x0d）

### std.core.unicode / std.unicode

平台无关 Unicode 编码；`std.unicode.encode_utf8` 是 `src/unicode.rasm` 中的非 core 包装。

- `src/core/unicode.rasm`：核心实现
- `src/unicode.rasm`：非 core 包装
- `std.core.unicode.encode_utf8` / `std.unicode.encode_utf8(rdi=codepoint, rsi=buf, rdx=len)` -> `rax=写入字节数` 或 `STD_ERR`：按 UTF-8 编码到 `buf`，校验码点范围并拒绝代理项；容量不足或非法码点时不写入

### std.process

跨平台进程接口；平台实现由 `src/process.rasm` include `src/process.linux.rasmh`。

- `src/process.rasm`：跨平台接口
- `src/process.linux.rasmh`：Linux `exit` 系统调用实现
- `std.process.exit(rdi=status)`：退出进程，不返回
