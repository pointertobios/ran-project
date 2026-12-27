# metaverse

`metaverse` 是基于 ran-project 自举工具链开发的 x86-64 操作系统内核。内核从 Multiboot2 的 32 位入口
启动，切换到 64 位长模式后初始化虚拟地址空间、物理页框分配器与中断向量表，并映射 framebuffer 清屏。

入口流程、镜像布局、页表映射、内存分配器、中断与缺页处理等实现细节记录在对应源文件注释中。

## 源码结构

### 入口与内核

- `src/defs.rasmh`：内核各模块共享常量与 Multiboot2 信息常量。
- `src/entry/entry.rasm`、`src/entry/entry.rasmh`：内核入口与 Multiboot2 头。
- `src/kernel/main.rasm`：64 位内核主程序。
- `src/kernel/multiboot.rasm`、`src/kernel/multiboot.rasmh`：Multiboot2 information tag 查找。
- `src/kernel/framebuffer.rasm`、`src/kernel/framebuffer.rasmh`：framebuffer 查找、映射与清屏。
- `src/kernel/interrupt.rasm`、`src/kernel/interrupt.rasmh`：IDT、统一中断入口与缺页异常处理。

### 内存管理

- `src/mm/vmem.rasm`、`src/mm/vmem.rasmh`：虚拟地址空间分配与页表映射。
- `src/mm/pmm.rasm`、`src/mm/pmm.rasmh`：物理页框分配器。
- `src/mm/allocator.rasm`、`src/mm/allocator.rasmh`：内核通用分配器。

### 构建与验证产物

- `build/mtvs.mb2`：由 `build/src/` 下各模块目标文件与 `build/std/std.core.ranlib` 经 `rld raw`
  链接生成的 Multiboot2 原始内核镜像。
- `build/src/`：`rasm` 输出的各模块目标文件。
- `build/disk.img`、`build/grub.cfg`、`build/OVMF_VARS.4m.fd`：QEMU/OVMF 验证环境产物。
- `Makefile`：内核镜像构建与 QEMU 验证规则。
- 注意：段模型与显式链接脚本迁移暂不包含 `metaverse`；新版 `rld raw` 不再提供默认链接脚本、默认段属性或默认
  地址，该内核构建不在本轮迁移范围内。

## 模块头文件约定

- 除共享常量 `src/defs.rasmh` 和主入口模块 `src/kernel/main.rasm` 外，每个模块在同目录提供与源码同名的
  `.rasmh`，只声明该模块 `.export` 的符号。
- 其他模块通过 `.include` 引入这些头文件，不再手写 `.extern`。
- `entry.rasm` 对 `mtvs.kernel.main.kmain` 的引用仍以 `.extern` 直接声明。

## 构建与运行

在仓库根目录通过 rmake 执行 metaverse 子项目目标（需要 grub、QEMU/OVMF 等环境）：

```sh
./.install/rmake metaverse
./.install/rmake metaverse init-check
./.install/rmake metaverse run
./.install/rmake metaverse clean
```
