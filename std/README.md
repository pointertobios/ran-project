# std

`std` 是 ran-project 的标准库，使用点分命名空间组织模块。标准库提供两个产物：

- `std.ranlib`：完整标准库，包含所有平台无关与 Linux 包装模块。
- `std.core.ranlib`：仅包含 `std.core` 模块，不依赖任何操作系统接口。

两者都是单个 ELF64 `ET_REL` 对象；不同模块的已定义全局符号名必须唯一，本地符号按对象内索引区分、允许跨模块同名（内部标签仍建议带模块前缀）。

## 设计约定

### 平台边界与命名空间

- `std.core`：实现不依赖任何平台和操作系统的库与共享定义。
- 不依赖平台的功能必须在 `std.core` 中实现；非 core 命名空间只提供跨平台包装，适合直接使用的危险操作
  不提供非 core 包装。
- 其余命名空间可以依赖操作系统。
- 直接依赖操作系统的源码使用 `.linux.rasm` / `.linux.rasmh` 后缀，例如 `src/io/file.linux.rasmh`。
- 其它程序不能直接 include、汇编或调用平台实现文件，必须通过跨平台实现文件间接 include 和调用。
  例如程序只使用 `src/io/file.rasm`，由它 include `src/io/file.linux.rasmh`。

### 内存、字符串与状态

- 传递内存区域时统一传入 `ptr` 与 `len`，禁止首尾指针（start/end）。
- 禁止 C 式字符串：所有字符串必须显式携带长度（汇编期常量或运行时计算值），不提供依赖终止符的接口。
- `std.core` 只能包含代码，禁止定义会成为程序符号的变量或数据对象（包括全局/本地数据标签及 `.uXX`、
  `.str`、`.rstr`、`res(n)` 等）；汇编期常量使用 `alias`，运行期状态由调用方传入结构地址或由非 core
  包装持有。

### 源码与头文件布局

- 源码位于 `src/`，直接被汇编的源码使用 `.rasm`，被 `.include` 的共享源码使用 `.rasmh`。
- 每个源码文件必须显式用 `.section <name>` 选择命名段，没有默认段；段名与最终属性由程序链接脚本显式指定。
- 对外 `.extern` 声明与共享常量位于 `include/std/`。
- 外部程序汇编时使用 `--include-dir std/include`，例如 `.include "std/io/file.rasmh"`。
- 平台实现文件不得放入 `include/`。

## 对外头文件

### 基础定义与内存

- `include/std/core/defs.rasmh`：平台无关状态常量（同时是 `std.core` 对外头文件）。
- `include/std/core/allocator.rasmh`：分配器结构布局常量与 `std.core.allocator.*` 声明。
- `include/std/core/mem.rasmh`、`include/std/mem/copy.rasmh`、`include/std/mem/compare.rasmh`、
  `include/std/mem/fill.rasmh`：核心与非 core 内存操作声明。
- `include/std/mem/allocate.rasmh`：`std.mem.*` 声明与 `std.mem.allocator` 分配器结构地址。

### 容器、解析与文本

- `include/std/core/buf.rasmh`、`include/std/buf.rasmh`：缓冲区接口与布局常量。
- `include/std/core/parse.rasmh`、`include/std/parse.rasmh`：整数解析与格式化声明。
- `include/std/core/text.rasmh`、`include/std/text.rasmh`：文本操作声明。
- `include/std/core/unicode.rasmh`、`include/std/unicode.rasmh`：Unicode 编码声明。

### I/O 与进程

- `include/std/io/file.rasmh`：`std.io.file.*` 声明。
- `include/std/io/stdio.rasmh`：标准输入输出包装声明与描述符常量。
- `include/std/process.rasmh`：`std.process.*` 声明。

## 模块说明

### std.core.defs

- `include/std/core/defs.rasmh`：平台无关状态常量 `STD_OK = 0`、`STD_ERR = -1`、`STD_EOF = -2`、
  `STD_TOO_LONG = -3`，供外部 include。

### std.io.file

跨平台文件读写库。`src/io/file.rasm` 汇编进入 `std.ranlib`；动态 `std.buf` 版本由
`src/io/file_buf.rasm` 提供。其它程序链接 `.install/std.ranlib`，不得直接使用
`src/io/file.linux.rasmh`。

- **实现文件**
  - `src/io/file.rasm`：跨平台接口与通用读写封装。
  - `src/io/file.linux.rasmh`：Linux 系统调用实现，仅由 `file.rasm` include。
- **通用约定**：所有 `path` 参数以 `rdi=path, rsi=path_len` 传入；未特别说明时失败返回 `STD_ERR`。
- **基础文件操作**
  - `std.io.file.open_read(rdi=path, rsi=path_len)` -> `rax=fd`。
  - `std.io.file.open_write(rdi=path, rsi=path_len)` -> `rax=fd`（创建或截断，权限 `0644`）。
  - `std.io.file.close(rdi=fd)` -> `rax=0`。
  - `std.io.file.read_fd(rdi=fd, rsi=buf, rdx=count)` -> `rax=字节数`。
  - `std.io.file.write_all_fd(rdi=fd, rsi=buf, rdx=len)` -> `rax=0`。
- **整个文件读写**
  - `std.io.file.read_file(rdi=path, rsi=path_len, rdx=buf, rcx=capacity)` -> `rax=字节数`；
    文件超过容量返回 `STD_ERR`。
  - `std.io.file.write_file(rdi=path, rsi=path_len, rdx=buf, rcx=len)` -> `rax=0`。
  - `std.io.file.read_all(rdi=path, rsi=path_len, rdx=buf, rcx=len)` -> `rax=字节数`：与 `read_file` 相同。
- **流式读取**
  - `std.io.file.read_all_fd(rdi=fd, rsi=buf, rdx=len)` -> `rax=字节数` 或 `STD_ERR`：读到 EOF，
    不关闭 fd；容量不足返回失败。
  - `std.io.file.read_line_fd(rdi=fd, rsi=buf, rdx=len)` -> `rax=字节数` / `STD_EOF` /
    `STD_TOO_LONG` / `STD_ERR`：读取一行，去掉行尾 LF 及紧邻 CR，不追加终止符；超长时排空当前行并
    返回 `STD_TOO_LONG`。
- **元数据**
  - `std.io.file.mtime(rdi=path, rsi=path_len)` -> `rax=秒, rdx=纳秒`；失败返回 `rax=STD_ERR, rdx=0`。
  - `std.io.file.chmod(rdi=path, rsi=path_len, rdx=mode)` -> `rax=0` 或 `STD_ERR`。
- **动态缓冲区版本**：由 `src/io/file_buf.rasm` 提供，链接 `.install/std.ranlib` 即可使用。
  - `std.io.file.read_all_buf(rdi=path, rsi=path_len, rdx=buf)` -> `rax=字节数` 或 `STD_ERR`：
    按需扩展 `std.buf`，成功时覆盖 `buf` 内容。
  - `std.io.file.read_all_fd_buf(rdi=fd, rsi=buf)` -> 同上，不关闭 fd。
  - `std.io.file.read_line_buf(rdi=fd, rsi=buf)` -> `rax=字节数` / `STD_EOF` / `STD_ERR`：
    读取一行到 `std.buf`，去掉行尾 LF 及紧邻 CR。

### std.core.allocator

平台无关内存分配算法：按地址排序的块链表、首次适配、块拆分与空闲块合并。默认数据区 16 字节对齐；
`aligned_allocate` 支持 2 的幂对齐。核心分配器不持有全局状态，由调用方在 `rdi` 传入分配器结构地址。

- **布局**：`STD_ALLOCATOR_OFF_HEAD = 0`、`STD_ALLOCATOR_SIZE = 8`，见
  `include/std/core/allocator.rasmh`。
- **实现**：`src/core/allocator.rasm`。
- **接口**
  - `std.core.allocator.init(rdi=allocator)` -> `rax=0`：清空分配器状态。
  - `std.core.allocator.add_region(rdi=allocator, rsi=base, rdx=size)` -> `rax=0` 或 `STD_ERR`：
    将内存区域加入分配器（基址向上对齐 16 字节、长度向下对齐 16 字节）。
  - `std.core.allocator.allocate(rdi=allocator, rsi=size)` -> `rax=指针` 或 `0`：按 16 字节对齐分配。
  - `std.core.allocator.aligned_allocate(rdi=allocator, rsi=size, rdx=alignment)` -> `rax=指针` 或 `0`：
    `alignment` 必须为 2 的幂，小于 16 按 16 处理。
  - `std.core.allocator.deallocate(rdi=ptr)` -> `rax=0` 或 `STD_ERR`：释放块并合并相邻空闲块；
    空指针或已释放块返回 `STD_ERR`。

### std.mem

操作系统页分配及 `std.core.allocator` 的跨平台包装。`src/mem/allocate.rasm` include
`src/mem/allocate.linux.rasmh`，并维护全局分配器结构 `std.mem.allocator` 供核心分配器与 `std.buf`
包装使用。

- **实现**：`src/mem/allocate.rasm`（跨平台封装与分配器结构）、`src/mem/allocate.linux.rasmh`
  （Linux `mmap` / `munmap` 页分配）。
- **接口**
  - `std.mem.page.allocate(rdi=size)` -> `rax=页对齐地址` 或 `0`。
  - `std.mem.page.deallocate(rdi=ptr, rsi=size)` -> `rax=0` 或 `STD_ERR`。
  - `std.mem.allocate(rdi=size)` -> `rax=指针` 或 `0`：按 16 字节对齐，按需扩展区域后调用
    `std.core.allocator`。
  - `std.mem.aligned_allocate(rdi=size, rsi=alignment)` -> `rax=指针` 或 `0`：按 2 的幂对齐，按需
    扩展区域后调用 `std.core.allocator.aligned_allocate`。
  - `std.mem.deallocate(rdi=ptr)` -> `rax=0` 或 `STD_ERR`。

### std.io

标准输入输出包装，依赖 `std.io.file` 与系统调用实现。

- **头文件与实现**：`include/std/io/stdio.rasmh`（描述符常量 `STDIN_FD = 0`、`STDOUT_FD = 1`、
  `STDERR_FD = 2`）、`src/io/stdio.rasm`。
- **接口**
  - `std.io.read_stdin(rdi=buf, rsi=len)` -> `rax=字节数` 或 `STD_ERR`。
  - `std.io.write_stdout(rdi=buf, rsi=len)` -> `rax=0` 或 `STD_ERR`。
  - `std.io.write_stderr(rdi=buf, rsi=len)` -> `rax=0` 或 `STD_ERR`。
  - `std.io.write_line_stdout(rdi=buf, rsi=len)` -> `rax=0` 或 `STD_ERR`：写入内容后写入换行。

### std.core.mem / std.mem

平台无关内存操作；非 core 文件提供薄包装。

- **实现**：`src/core/mem.rasm`；包装为 `src/mem/copy.rasm`、`src/mem/compare.rasm`、
  `src/mem/fill.rasm`。
- **接口**
  - `std.core.mem.copy` / `std.mem.copy(rdi=dst, rsi=src, rdx=len)` -> `rax=0`：按源和目标地址自动
    选择正向或反向复制，支持重叠区域（memmove 语义）。
  - `std.core.mem.compare` / `std.mem.compare(rdi=a, rsi=b, rdx=len)` -> `rax=-1/0/1`：按无符号字节
    比较，小于/等于/大于分别返回 -1/0/1；返回时保留原 `rdi` / `rsi`。
  - `std.core.mem.fill` / `std.mem.fill(rdi=dst, rsi=len, rdx=value)` -> `rax=0`：将低 8 位填充到
    目标区域。

### std.core.buf / std.buf

动态字节缓冲区。结构占 24 字节，字段偏移见 `include/std/core/buf.rasmh`：
`STD_BUF_OFF_PTR = 0`、`STD_BUF_OFF_LEN = 8`、`STD_BUF_OFF_CAP = 16`、`STD_BUF_SIZE = 24`。

- **实现**：`src/core/buf.rasm`（平台无关算法；需要分配存储的函数额外以 `rdi` 接收分配器结构地址）；
  `src/buf.rasm`（非 core 包装，使用 `std.mem.allocate` 按需扩展并传入 `std.mem.allocator`）。
- **`std.buf.*` 接口**
  - `init(rdi=buf)` -> `rax=0`。
  - `free(rdi=buf)` -> `rax=0` 或 `STD_ERR`：释放存储并清空结构，空缓冲区可重复释放。
  - `reserve(rdi=buf, rsi=capacity)` -> `rax=0` 或 `STD_ERR`：确保容量不少于 `capacity`，按倍增扩容。
  - `resize(rdi=buf, rsi=new_len)` -> `rax=0` 或 `STD_ERR`：调整长度；扩容部分内容不保证初始化。
  - `append(rdi=buf, rsi=src, rdx=len)` -> `rax=0` 或 `STD_ERR`。
  - `insert(rdi=buf, rsi=offset, rdx=src, rcx=len)` -> `rax=0` 或 `STD_ERR`。
  - `delete(rdi=buf, rsi=offset, rdx=count)` -> `rax=0` 或 `STD_ERR`。
  - `swap(rdi=a, rsi=b)` -> `rax=0`：交换 `ptr`、`len`、`cap` 字段，不复制或释放存储。
- **`std.core.buf.*` 附加接口**：在相同接口基础上额外以 `rdi` 接收分配器结构地址。
  - `reserve(rdi=allocator, rsi=buf, rdx=capacity)` -> `rax=0` 或 `STD_ERR`。
  - `resize(rdi=allocator, rsi=buf, rdx=new_len)` -> `rax=0` 或 `STD_ERR`。
  - `append(rdi=allocator, rsi=buf, rdx=src, rcx=len)` -> `rax=0` 或 `STD_ERR`。
  - `insert(rdi=allocator, rsi=buf, rdx=offset, rcx=src, r8=len)` -> `rax=0` 或 `STD_ERR`。
  - `init`、`free`、`delete`、`swap` 及以下辅助函数不需要分配器结构地址。
  - `std.core.buf.next_capacity(rdi=buf, rsi=required)` -> 新容量或 `0`。
  - `std.core.buf.install(rdi=buf, rsi=newptr, rdx=newcap)` -> `rax=0` 或 `STD_ERR`：安装新存储并
    迁移旧内容。
- **边界约定**：`src` 指向外部内存；`offset` 必须在 `[0, len]` 内，删除范围不得越界。
- `std.buf` 及其依赖模块均包含在 `std.ranlib` 中。

### std.core.parse / std.parse

平台无关整数解析与进制转换；提供 2/8/10/16 进制各自独立的函数版本，不处理进制前缀。

- **实现**：`src/core/parse.rasm`；非 core 包装为 `src/parse.rasm`。
- **解析接口**：`std.core.parse.*` / `std.parse.*`
  - `u32_bin` / `u32_oct` / `u32_dec` / `u32_hex(rdi=ptr, rsi=len)` -> `rax=value, rdx=已消费字节数`；
    失败时 `rdx=0`。
  - `u64_bin` / `u64_oct` / `u64_dec` / `u64_hex(rdi=ptr, rsi=len)` -> 同上，溢出时失败。
  - `u32` / `u64` 为十进制兼容入口，等价于 `u32_dec` / `u64_dec`。
  - 只解析对应进制数字，不跳过空白，遇到非当前进制数字即停止；至少消费 1 个数字，否则失败。
- **格式化接口**：`std.core.parse.*` / `std.parse.*`
  - `u64_to_bin` / `u64_to_oct` / `u64_to_dec` / `u64_to_hex(rdi=value, rsi=buf, rdx=len)` ->
    `rax=写入字节数` 或 `STD_ERR`。
  - 十六进制输出使用小写 `a-f`；不追加终止符；长度不足时不写入并返回 `STD_ERR`。

### std.core.text / std.text

平台无关文本操作。

- **实现**：`src/core/text.rasm`；非 core 包装为 `src/text.rasm`。
- **接口**：`std.core.text.*` / `std.text.*`
  - `count_lines(rdi=ptr, rsi=len)` -> `rax=行数`（换行符数量 + 1）。
  - `find_line(rdi=ptr, rsi=len, rdx=line)` -> `rax=行首指针, rdx=该行长度`；不存在时 `rax=0, rdx=0`。
  - `trim(rdi=ptr, rsi=len)` -> `rax=裁剪后起始指针, rdx=裁剪后长度`：裁剪两端 ASCII 空白
    （0x09–0x0d、0x20）。
  - `equals(rdi=a, rsi=a_len, rdx=b, rcx=b_len)` -> `rax=1/0`：按字节比较两个字符串是否完全相等。
  - `starts_with(rdi=text, rsi=text_len, rdx=prefix, rcx=prefix_len)` -> `rax=1/0`：判断前缀。
  - `skip_ws(rdi=ptr, rsi=len)` -> `rax=跳过后起始指针, rdx=剩余长度`：跳过前导空白
    （0x20、0x09、0x0d）。

### std.core.unicode / std.unicode

平台无关 Unicode 编码；`std.unicode.encode_utf8` 为 `src/unicode.rasm` 中的非 core 包装。

- **实现**：`src/core/unicode.rasm`；非 core 包装为 `src/unicode.rasm`。
- **接口**：`std.core.unicode.encode_utf8` / `std.unicode.encode_utf8(rdi=codepoint, rsi=buf, rdx=len)`
  -> `rax=写入字节数` 或 `STD_ERR`：按 UTF-8 编码，校验码点范围并拒绝代理项；容量不足或非法码点时不写入。

### std.process

跨平台进程接口；平台实现由 `src/process.rasm` include `src/process.linux.rasmh`。

- **实现**：`src/process.rasm`（跨平台接口）、`src/process.linux.rasmh`（Linux `exit`、`fork`、
  `execve`、`wait4`、`chdir` 系统调用实现）。
- **接口**
  - `std.process.exit(rdi=status)`：退出进程，不返回。
  - `std.process.run_shell(rdi=cmd, rsi=len, rdx=envp)` -> `rax=退出码` 或 `STD_ERR`：经
    `/bin/sh -c` 执行命令，`envp` 为环境变量指针数组；命令非零退出或被信号终止时返回非零状态。
  - `std.process.set_cwd(rdi=path, rsi=len)` -> `rax=0` 或 `STD_ERR`：切换当前工作目录。
