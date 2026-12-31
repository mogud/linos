# LinOS

用 [Lin](https://github.com/linlang-dev/lin) 编写的 x86_64 图形操作系统。从 UEFI 引导、内核和驱动到编辑器与浏览器，全部使用 Lin。把编译器打进镜像后，可以在 LinOS 里修改、编译并运行 Lin 程序。

*An experimental x86_64 operating system written in Lin, with a graphical desktop, an in-guest compiler and a browser that renders its own project site.*

![LinOS 在 QEMU 中编译并执行 Hello, LinOS!，右侧的 LinScope 正在绘制双通道波形和频谱](site/assets/desktop.png)

[项目主页](https://mogud.github.io/linos/) · [English](https://mogud.github.io/linos/en.html) · [桌面手册](docs/desktop.md) · [系统调用](docs/abi.md) · [实现历程](docs/history.md) · [Lin 问题记录](docs/lin-issues.md)

## 启动

当前构建流程使用 Windows PowerShell 和 [just](https://github.com/casey/just)。宿主需要 Lin `0.23.0-beta.2` 或兼容的开发版。WSL 2 中需要 `qemu-system-x86_64`、OVMF、`objdump`、可读写的 `/dev/kvm` 和 GTK 图形显示环境。默认发行版为 `Ubuntu-24.04`。

在仓库根目录执行以下命令。若同级有匹配的 `lin` 源码树，构建脚本会自动查找其中的 `.lin/bin/lin.exe`，否则使用 PATH 中的 `lin`。

```powershell
just doctor
just desktop
```

第一次使用 `just desktop` 会构建并启动。之后用 `just run` 打开同一块磁盘。想从干净的示例开始，用 `just demo` 打开临时磁盘，退出后丢弃这次修改。

| 额外能力 | 构建时需要 |
| --- | --- |
| 系统内编译 | 含 `compiler`、`core`、`std` 和 `runtime` 的 Lin 源码树，默认 `../lin` |
| LinScope 示波器 | 同级的 [rv32](https://github.com/mogud/rv32) 和 [scope](https://github.com/mogud/scope) 仓库 |
| 中文桌面 | 含中文字形的 TrueType 字体。找不到时使用英文界面 |

可用 `LIN_BIN`、`LIN_SYSROOT`、`RV32_DIR`、`SCOPE_DIR` 和 `LINOS_CJK_FONT` 指定路径。[详细配置与故障排查](docs/desktop.md#环境配置)

## 进桌面后试这三件事

1. **改一行，按 F5。** 默认打开 `/work/hello_self/src/main.lin`。修改 `Println` 的字符串，查看输出。再试一次语法错误，按 `F8` 定位当前文件的诊断。
2. **同时开几个窗口。** 从顶栏启动 LinScope，按 `F1` 打开终端，输入 `pwd`。用 `Alt+Tab` 切换，`Ctrl+Esc` 找回最小化的窗口。按 `Ctrl+,` 切换浅色主题或启动应用。
3. **用 LinOS 浏览自己的主页。** 打开浏览器，点击「编译示例」或「启动指南」。按 `Ctrl+S` 保存页面到 `/work/downloads`，在文件管理器中查看。整个过程可离线完成。

## 构建与验证

| 命令 | 用途 |
| --- | --- |
| `just build-all` | 重建内核、应用、桌面资源和 128 MiB FAT32 镜像 |
| `just test-all` | 构建后运行装载器、文件系统、磁盘迁移、网络、编辑器和浏览器的宿主测试 |
| `just check-purity` | 检查内核反汇编中的 SIMD 寄存器和栈下方访问 |
| `just run-headless` | 在磁盘副本中验证启动、异常隔离、文件、进程、线程与网络 |
| `just test-desktop` | 通过 QEMU 输入验证桌面交互、离线主页及重建后重启，截图保存在 `build/smoke/` |

**工作区** 请把项目放在 `/work`。`just build-all` 会迁移原有文件，并保留上一版 `build/desktop.img.previous`。首次构建也能读取旧版 `build/disk.img`。重建前请退出 QEMU。详见[磁盘与恢复](docs/desktop.md#磁盘与恢复)。

LinOS 目前面向单处理器 QEMU 实验环境。键盘输入以 ASCII 为主，浏览器支持部分 HTML 和 CSS，不执行 JavaScript。浏览器和 `fetch` 的 HTTPS 连接会跳过证书验证，请勿用于登录或传输敏感信息。
