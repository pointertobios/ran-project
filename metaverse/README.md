# metaverse

`metaverse` 是基于 ran-project 自举工具链开发的 x86-64 操作系统内核，当前从 Multiboot2 32 位入口开始，切换到 64 位长模式后由 `main.rasm` 解析 framebuffer 并将屏幕填白。

## 目录结构

- `src/defs.rasmh`：内核各模块共享的地址与 Multiboot2 信息常量
- `src/entry.rasm`：内核入口、Multiboot2 头、GDT、栈、页表与长模式切换
- `src/main.rasm`：64 位内核主程序，解析 Multiboot2 information 的 framebuffer 项并清屏
- `build/entry.mb2`：由 `build/entry.obj`、`build/main.obj` 与 `build/std/std.core.ranlib` 经 `rld raw` 链接生成的 Multiboot2 原始内核镜像
- `build/entry.obj`：`rasm` 输出的入口目标文件
- `build/main.obj`：`rasm` 输出的主程序目标文件
- `build/disk.img`：带 GPT 分区表的验证磁盘镜像
- `build/grub.cfg`：GRUB 配置副本
- `build/OVMF_VARS.4m.fd`：QEMU/OVMF 使用的独立 UEFI 变量文件

## 内核镜像布局

| 偏移   | 内容                                                                                                      |
| ------ | --------------------------------------------------------------------------------------------------------- |
| `0x00` | Multiboot2 头，8 字节对齐                                                                                 |
| `0x10` | Address tag（type 2）：`header_addr = load_addr = 0x100000`，`load_end_addr = 0` 表示加载整个镜像，无 BSS |
| `0x28` | Entry address tag（type 3）：`entry_addr = 0x100080`                                                      |
| `0x38` | Framebuffer tag（type 5）：`width = 1920`、`height = 1080`、`depth = 32`                                  |
| `0x50` | Information request tag（type 1）：请求 mbi tag `1, 2, 3, 6, 8, 15, 16`                                   |
| `0x78` | End tag（type 0）                                                                                         |
| `0x80` | `_start`：32 位入口                                                                                       |

镜像由 bootloader 加载到 `0x100000`，入口运行在 32 位保护模式。按 Multiboot2 规范，入口处 `EAX = 0x36d76289`，`EBX` 指向启动信息结构。

共享常量定义在 `src/defs.rasmh`：`IMAGE_BASE = 0x100000`、`HIGH_DELTA = 0xffff800000000000`、`MB2_INFO_MAX = 32768` 与 Multiboot2 tag 字段偏移。`entry.rasm` 使用 `.address IMAGE_BASE` 设置低地址符号基址，低地址跳板是 64 位代码，因此在其之前切换到 `.amd64`；页表之后使用 `.address + HIGH_DELTA` 将后续 64 位入口符号平移到高 canonical 区域。`main.rasm` 不单独设置 `.address`，由 `rld raw` 从 `entry.obj` 末尾地址顺序延续其符号地址。

Multiboot2 头中的 framebuffer tag 只包含分辨率与深度字段，不包含像素格式字段；`depth = 32` 请求 32 位/像素 framebuffer。QEMU/OVMF 下 GRUB 返回的像素布局为红/绿/蓝字段位置 `16/8/0`，即小端内存中的 BGR8/BGRX 格式。

Information request tag 用于声明内核希望获取的 Multiboot2 信息 tag；bootloader 会在启动信息结构中提供其支持且可用的对应信息，不保证全部存在。

### 入口流程

32 位启动阶段由 `_start` 依次调用 `save_mb2_header`、`setup_gdt`、`copy_mb2_info`、`init_page_tables`、`detect_cpu_features` 与 `enter_long_mode` 完成。

1. `_start` 首先设置 `esp = stack_top` 与关闭中断，栈空间由 `.u8 res(4096)` 预留于低地址镜像中；随后立即将 `EAX` 的 Multiboot2 magic 与 `EBX` 的 information 表物理地址写入高地址空间的 `mb2_boot_info_*` 保存区。
2. 加载 GDT：`0x08` 为平坦 64 位代码段（L=1），`0x10` 为平坦数据段，并重新装载数据段寄存器；随后按 information 表头的 `total_size` 将整张表复制到高地址缓冲区 `mb2_info_copy`（上限 `MB2_INFO_MAX = 32768` 字节）。
3. `init_page_tables` 在开启分页前填充 `pd_high0`–`pd_high3` 四张页目录表，把物理 `0–4GiB` 按 2MiB 页建立映射。随后用 CPUID 检测 CPU 特性；检测 LA57（CPUID.07H:ECX[16]）以决定是否启用 5 级页表。按 CPU 支持情况开启 CR0 保护位、CR4 特性位（PAE、按需开启 LA57、DE、PSE、MCE、PGE、OSFXSR、OSXMMEXCPT、FSGSBASE、SMEP、SMAP、UMIP、PKE、PKS）与 EFER 特性位（LME、SCE、NXE、FFXSR）。
4. 页表分为高地址路径与临时低地址路径：高地址路径通过 `pdpt_high[0..3]` 与 `pd_high0`–`pd_high3` 将物理 `0–4GiB` 映射到高 canonical 地址 `0xffff800000000000` 起始的区域；低地址路径仅为 32 位切换代码所在的第一个 4KiB 页建立临时映射。`pml5[0]` 与 `pml5[511]` 均指向 `pml4`，因此 4 级与 5 级模式共用同一组 `pml4` 及以下页表。
5. 按 CPUID 的 LA57 结果选择顶层页表，CR3 指向 `pml5`（支持 LA57）或 `pml4`（不支持 LA57），设置 CR0.PG 后通过远跳转进入 `GDT_CODE64:low_trampoline`；低地址跳板再跳转到高地址 `entry64`。
6. `entry64` 立即把 `rsp` 设置为 `stack_top + HIGH_DELTA`，复用同一块 4096B 栈空间；随后用 `gdt_desc64` 将 GDTR 基址切换到高地址，按 `CR4.LA57` 选择顶层页表，清除 `pml5[0]` 或 `pml4[0]` 并重新加载 CR3 刷新 TLB，最终仅保留高地址映射，然后把 `mb2_info_copy` 指针放入 `rdi` 并调用 `kmain`；`kmain` 返回后进入死循环。

### 内核主程序

`main.rasm` 中的 `kmain` 按 8 字节对齐遍历 Multiboot2 information tag，查找 type 8 的 framebuffer tag，读取 `framebuffer_addr`、`framebuffer_pitch`、`framebuffer_width`、`framebuffer_height`、`framebuffer_bpp` 与 `framebuffer_type`。对直接 RGB（type 1）且 bpp 为 8 的倍数的 framebuffer，通过高地址直接映射 `HIGH_DELTA + framebuffer_addr` 按 pitch 逐行把 `width * bpp / 8` 字节填为全 1，即白色；完成后进入死循环。

由于 32 位兼容模式在开启分页后仍以低 32 位线性地址取指，必须保留切换用单页低地址映射，无法在切换前完全省去；该映射在进入高地址入口后立即移除。
