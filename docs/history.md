# LinOS 的实现历程

[当前桌面与启动方式](../README.md) · [ABI](abi.md) · [Lin 问题记录](lin-issues.md)

## M1 · 从固件进入用户态

UEFI 引导获取 GOP 帧缓冲和内存映射。内核配置 GDT、TSS、IDT、PIC、物理页分配和四级页表。用户程序通过 `SYSCALL` 进入内核，拥有独立的 `CR3`。内核装载器直接读取 `ar` 内的 ELF64 `ET_REL`，解析对 `PAL.A` 的引用。

最早的桌面提供双缓冲、顶栏、终端、PS/2 输入和 VMMouse 绝对坐标。`fault_test` 主动触发用户态缺页异常，用来检查内核能否继续运行。

## M2 · 可写磁盘与进程

PCI 和 VirtIO-blk 接入 FAT32，支持长文件名。宿主上的 `tools/mkfat32` 负责生成镜像。文件接口、管道、子进程和 Shell 让程序可以从磁盘加载，平台接口覆盖到 30 项。

## M3 · 系统内编译与示波器

4 MiB 用户主栈、线程切换、浮点上下文、futex 和 TLS 将平台接口扩展到 37 项。Lin 编译器开始在系统内构建并运行示例。早期示例打印 `SELF_HOST_COMPILE_OK`。

[rv32](https://github.com/mogud/rv32) 作为 Ring 3 进程运行 [scope](https://github.com/mogud/scope) 的 RV32IM 固件。示波器使用模拟 ADC，显示双通道采样和频谱。

![早期 LinScope 窗口](assets/linos_scope.png)

## M4 · 网络与浏览器

VirtIO-net 接入 Ethernet、ARP、IPv4、ICMP、UDP、TCP 和回环接口，补齐 47 项 Lin PAL 调用。`fetch` 和浏览器使用 `std.tls`。下图来自早期版本，HTTPS 连接未校验证书。

![早期浏览器访问 Lin 官网](assets/linos_browser_live.png)

浏览器逐步加入 DOM、CSS 级联、Flex 和 Grid 子集、TrueType 光栅化、gzip、PNG、JPEG、SVG 图标、表格、阴影和渐变。

![早期浏览器渲染测试页](assets/linos_browser_showcase.png)

## 桌面与工作区

图形应用可在单个虚拟 CPU 上轮流运行。文件管理器、编辑器和图片查看器共用 Studio 程序，浏览器与 Studio 共用绘图和字体代码。窗口接口增加 `os_win_open`，允许应用用一个完整路径请求打开文件。

默认启动进入桌面，完整自检改在独立的磁盘副本运行。镜像更新时从原盘迁移工作区。[桌面手册](desktop.md) 记录当前操作方式与限制。
