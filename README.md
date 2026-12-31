# LinOS

**100% 纯 [Lin](https://github.com/linlang-dev/lin) 语言编写的 `x86_64` UEFI 图形操作系统** —— 零 C 代码、零外部汇编器、零外部链接器，完整实现 Lin 的 **47/47 `*-custom` PAL 契约** 与 **6 个 `os_win_*` 图形窗口 ABI**。

A 100% pure-Lin `x86_64` UEFI graphical operating system with **zero C**, **zero external assembler**, and **zero external linker**, implementing Lin's complete **47/47 `*-custom` PAL contract** and **6 `os_win_*` GUI syscalls**.

---

## 实拍截图 / Screenshots

### 纯 Lin 浏览器访问真实公网 `https://linlang-dev.github.io/lin/`（TLS 1.3 + gzip + CSS + SVG Sprite）
![LinOS Browser Live](docs/assets/linos_browser_live.png)

### 纯 Lin 浏览器渲染 M4.3 全特性演示页（`background-image` + 渐变 + `box-shadow` + SVG + PNG/JPEG + `<table>`）
![LinOS Browser M4.3 Showcase](docs/assets/linos_browser_showcase.png)

### `mogud/rv32` + `mogud/scope` 双通道 RV32IM 示波器运行于 LinOS Ring 3 窗口
![LinOS LinScope RV32IM](docs/assets/linos_scope.png)

---

## 核心特性与里程碑 / Features & Milestones

- **M1 — 微内核、Ring 3 隔离与图形桌面**
  - UEFI GOP 32bpp 双缓冲桌面合成器、顶部状态栏、交互式终端窗口、`vmmouse` 1:1 绝对坐标鼠标（附 PS/2 回退）。
  - GDT/TSS/IDT/PIC、PMM + 4 级页表 VMM、独立 `CR3` 进程与 `SYSCALL`/`SYSRET` 隔离；`#PF`/`#GP` 仅终止异常用户进程，内核与桌面保持响应。
  - 原生纯 Lin `ar` + `ELF64 ET_REL` 装载器（0 `PT_TLS`，仅 `R_X86_64_64` / `R_X86_64_PC32`）与 `PAL.A` 符号绑定。
  - 内核 `BOOTX64.EFI` 经 `objdump` 检验保持 **0 XMM/YMM/ZMM**、**0 Red Zone**。
- **M2 — 磁盘存储、FAT32 与进程/Shell**
  - PCI + legacy `VirtIO-blk` 驱动、可读写 LFN FAT32 文件系统（断电持久化）。
  - 纯 Lin `tools/mkfat32` 宿主机镜像打包工具、匿名管道、嵌套 `spawn` 与交互式 Shell（`ls`、`cat`、`cd`、`pwd`、`mkdir`、`rm`、`write`、`run`）。
  - 完整 `pal_fs` (11) + `pal_process` (9) → **30/47 PAL**。
- **M3 — 多线程、自举编译器与 RV32IM 示波器**
  - 4 MiB 用户主栈、SSE/`FXSAVE64` 上下文切换与完整 `pal_threads` (7) → **37/47 PAL**。
  - 在 LinOS 内直接运行自举 `lin` 编译器编译并执行 `/work/hello_self.a`（`SELF_HOST_COMPILE_OK`）。
  - 直接运行原仓移植的 [`mogud/rv32`](https://github.com/mogud/rv32) 与 [`mogud/scope`](https://github.com/mogud/scope)（RV32IM 双通道示波器 + FFT）。
- **M4 — 网络协议栈与纯 Lin 现代浏览器（M4.0–M4.3）**
  - PCI `VirtIO-net` + 纯 Lin Ethernet / ARP / IPv4 / ICMP / UDP / TCP + `127.0.0.1` 回环 → **47/47 完整 PAL**。
  - `apps/fetch` 命令行下载器与支持 **TLS 1.3**（`std.tls`）的图形浏览器 `apps/browser`：
    - **4 阶段管线**：完整 HTML DOM 树 → CSS 级联与计算样式（外部 `<link rel="stylesheet">`、`:root` CSS 变量与 `var(--*)`、`@media`、选择器权重、`[hidden]`/`visually-hidden`、`color-mix()`、`clamp()`/`calc()`、暗色可读 `<code>`、默认隐藏关闭 `<dialog>`、`table`/`textarea`）→ 盒模型 / Flexbox / CSS Grid / `position: absolute` / `#fragment` 锚点布局 → 2D 抗锯齿渲染。
    - **全文本 TrueType 字体引擎**：纯 Lin `glyf`/`loca` 光栅化（10–64px 任意字号、2048 槽缓存、UTF-8 CJK + 英文混排与 28+ 命名/数字 HTML 实体）。
    - **HTTP 压缩与图片解码**：纯 Lin RFC 1952 `gzip` / `deflate` 自动解压、8-bit PNG（含 Alpha）、Baseline JPEG 与 Base64 `data:` URI。
    - **视觉效果与矢量图标**：抗锯齿圆角/半透明盒、`box-shadow`、`linear-gradient`、`background-image: url(...)`（`cover` 裁剪缩放），以及纯 Lin **SVG `<symbol>` 雪碧图与路径描边/填充光栅化引擎**。

---

## 目录结构 / Repository Layout

```text
kernel/          # x86_64-uefi --bare --soft-float 内核（arch / mm / proc / gfx / wm / drivers / loader / fs / net）
user/pal/        # 用户态 PAL 存根库（PAL.A：47 lin_pal_* + 6 os_win_*）
apps/
  browser/       # 纯 Lin TLS 1.3 图形浏览器（DOM/CSS/Flex/Grid/TTF/gzip/PNG/JPEG/SVG）
  fetch/         # 命令行 HTTP/HTTPS 下载器
  hello/         # Ring 3 GC + 窗口交互演示
  fault_test/    # Ring 3 #PF 硬件隔离验证
  fs_test/       # FAT32 文件系统测试
  proc_test/     # 进程/管道测试
  thread_test/   # 多线程同步测试
  net_test/      # 网络与 TLS 1.3 端到端测试
tools/mkfat32/   # 纯 Lin FAT32 磁盘镜像构建工具
docs/
  abi.md         # 冻结的跨模块 ABI 与 syscall 契约
  lin-issues.md  # 开发过程中记录的 Lin 编译器问题与最小复现
justfile         # 跨环境便携构建、纯净度检查、单测与 QEMU 启动脚本
```

---

## 快速开始 / Quick Start

### 环境要求 / Prerequisites
- **Lin 编译器**：`0.23.0-beta.2+`（通过环境变量 `LIN_BIN` 与 `LIN_SYSROOT` 指定，仓库内无任何硬编码路径）
- **`just`** 命令运行器
- **WSL 2 / Linux QEMU**：`qemu-system-x86_64`（支持 KVM）、`ovmf`（`OVMF_CODE_4M.fd` / `OVMF_VARS_4M.fd`）、`objdump`

### 常用命令 / Commands

```powershell
# 设置 Lin 工具链环境变量（按本机实际路径配置）
$env:LIN_BIN = "<path-to-lin-executable>"
$env:LIN_SYSROOT = "<path-to-lin-sysroot>"

# 可选环境变量：
#   LINOS_CJK_FONT   自定义打包到 /fonts/cjk.ttf 的 TrueType 字体（未设置时自动查找系统字体）
#   RV32_DIR         可选 rv32 仓库目录（默认 ../rv32）
#   SCOPE_DIR        可选 scope 仓库目录（默认 ../scope）
#   LINOS_WSL_DISTRO WSL 发行版名称（默认 Ubuntu-24.04）

# 全量构建（用户态 PAL/Apps、可选 extras、128 MiB FAT32 磁盘镜像与 UEFI 内核）
just build-all

# 运行全部宿主机单元测试（loader / fs / mkfat32 / net）
just test-all

# 检查内核纯净度（0 XMM/YMM/ZMM、0 Red Zone）
just check-purity

# 启动 QEMU（KVM + OVMF + VirtIO-blk/net + vmmouse + GTK 图形窗口）
just run

# 无头串口自检
just run-headless
```

### 桌面终端常用命令

```text
help                     查看帮助
ip                       查看网络配置（SLIRP 默认 10.0.2.15）
ls /apps                 列出磁盘上的用户态 .a 程序
scope                    运行 RV32IM 双通道示波器
browser                  打开内置暗色主页 about:home
browser https://...      打开任意支持 TLS 1.3 的 HTTPS 网页
fetch <url>              下载文件
lin --version            在 LinOS 内运行自举 Lin 编译器
```

---

## 相关项目 / Related Projects

- [linlang-dev/lin](https://github.com/linlang-dev/lin) — Lin 编程语言与自举编译器
- [mogud/rv32](https://github.com/mogud/rv32) — 纯 Lin RV32IM 模拟器（含 LinOS `os_win_*` 后端）
- [mogud/scope](https://github.com/mogud/scope) — 纯 Lin RV32IM 双通道示波器固件
