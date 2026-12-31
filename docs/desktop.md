# LinOS 桌面手册

[返回 README](../README.md) · [系统调用](abi.md) · [Lin 问题记录](lin-issues.md)

## 环境配置

在 Windows 上用 PowerShell 从仓库根目录运行 `just`。第一次构建前执行 `just doctor`。脚本检查宿主编译器、可选仓库、字体、WSL 中的 QEMU、OVMF、`objdump` 与 KVM。启动图形窗口还需要 GTK 和可用的显示服务，例如 WSLg。

| 环境变量 | 默认值或用途 |
| --- | --- |
| `LIN_BIN` | 优先使用源码树下的 `.lin/bin/lin.exe`，其次使用 PATH 中的 `lin` |
| `LIN_SYSROOT` | 同级 `../lin`。指定时应与宿主编译器匹配。完整源码树才能把编译器打进镜像 |
| `RV32_DIR`、`SCOPE_DIR` | 默认在 `../rv32` 和 `../scope` 查找 `lin.toml`，两者齐备才显示示波器入口 |
| `LINOS_WSL_DISTRO` | `Ubuntu-24.04` |
| `LINOS_OVMF_CODE`、`LINOS_OVMF_VARS` | WSL 内的 `/usr/share/OVMF/OVMF_CODE_4M.fd`、`/usr/share/OVMF/OVMF_VARS_4M.fd` |
| `LINOS_UI_FONT`、`LINOS_BOLD_FONT`、`LINOS_MONO_FONT` | 宿主 Windows 字体目录中的 `segoeui.ttf`、`seguisb.ttf`、`consola.ttf` |
| `LINOS_CJK_FONT` | 含 TrueType 轮廓的中文字体。自动查找等线、黑体、华文细黑和 Noto Sans SC。设为 `-` 后重新构建可使用纯英文桌面，浏览器使用界面字体 |

若同级源码树没有已构建的编译器，可自行选择与源码匹配的可执行文件。例如在宿主 `lin` 已匹配时，运行以下命令。

```powershell
$env:LIN_BIN = (Get-Command lin.exe).Source
$env:LIN_SYSROOT = (Resolve-Path ..\lin).Path
just doctor
just build-all
just run
```

桌面开发期间验证过 `0.23.0-dev`，用 `3f9acae` 和 `0e35bfe`（原 `901dfdb`）对应的 Lin 源码完成了构建。部分 Windows 开发版构建会无诊断退出，见 [LIN-006](lin-issues.md)。如构建失败，请同时检查实际选用的二进制、源码树和退出码。

## 桌面操作

顶栏只列出已安装的应用。点击运行中的应用可切回窗口，再点一次最小化。一个应用有多个窗口时，从任务管理器按文件名或进程号选择。标题栏可拖动。右侧三个按钮依次为最小化、缩放或还原、关闭。

| 操作 | 按键 |
| --- | --- |
| 终端、应用菜单 | `F1` 或 `Ctrl+Alt+T`、`F2` |
| 切换可见窗口、最小化、缩放、请求关闭 | `Alt+Tab`、`Alt+M`、`Alt+Enter`、`Alt+F4` |
| 任务管理器、桌面设置 | `Ctrl+Esc`、`Ctrl+,` |
| 选择菜单项、确认、退出 | `↑` / `↓` 或 `Tab`、`Enter`、`Esc` |
| 关闭任务管理器选中的窗口 | `Delete` |

点击网络或计时区域查看内存、设备与编译器信息。顶栏显示开机时长。设置支持浅色和深色、静湖和渐变背景、中英文、开机打开编辑器或终端。重启和关机在蘑菇菜单中，需要再次确认。请先保存工作。

## 编辑与运行

默认示例为 `/work/hello_self/src/main.lin`。若旧盘保留了以前的示例，输出可能是 `SELF_HOST_COMPILE_OK`。`/examples/hello_self` 提供本次构建的模板。可用 `just demo` 打开一块临时新盘。

- `Ctrl+S` 保存，`Ctrl+Shift+S` 在同一目录另存，`Ctrl+O` 打开所在目录。`Ctrl+R` 从磁盘重新读取未修改的文档。
- `Shift` 配合方向键或鼠标拖选。`Ctrl+A/C/X/V` 全选、复制、剪切、粘贴。剪贴板仅供当前编辑器使用。`Ctrl+Z/Y` 撤销、重做，最多保留 40 次修改。
- `F5` 或 `Ctrl+Enter` 保存并编译。编辑器检查文件所在目录和 `src` 的上一级，找到 `lin.toml` 时构建工程，否则尝试单文件构建。编译期间可切换到其他窗口。返回编辑器按 `Esc` 可停止编译或正在执行的程序，退出码为 130。
- 编译器报告当前文件的位置时自动定位，`F8` 可再次跳转。`Ctrl+PageUp/PageDown` 翻看输出，鼠标滚轮可分别滚动正文和输出区。
- `Ctrl+Q` 或窗口关闭按钮请求关闭。未保存时，`Enter` 保存，`D` 放弃，`Esc` 返回。文件被其他窗口修改时，先另存或重新读取，避免覆盖其他修改。

编辑器通过 `std.process` 运行 `/apps/lin.a`，设置 `LIN_SYSROOT=/sysroot`，以 `--target x86_64-custom --static` 构建到 `/work` 中未占用的路径。只有构建成功且产物存在时才执行。每个运行窗口独立选择输出路径，结束后尝试清理。也可以按 `F1` 在终端手动操作。

```text
lin --version
lin build --target x86_64-custom --static /work/hello_self -o /work/hello.a
run /work/hello.a
```

## 文件和图片

![浅色桌面上的文件管理器](../site/assets/files.png)

文件管理器从 `/work` 开始，侧栏可进入示例、离线站点和磁盘根目录。方向键或滚轮选择，`Enter` 打开，`Backspace` 返回上一级，`F5` 刷新。`Ctrl+N` 新建文件，`Ctrl+Shift+N` 新建文件夹，`Ctrl+R` 重命名，`Ctrl+D` 复制文件，`Delete` 确认后删除。没有回收站。

HTML 交给浏览器，PNG 和 JPEG 交给图片查看器。查看器支持鼠标拖动、方向键平移、滚轮或 `+/-` 缩放，`0` 适应窗口，`1` 显示原始像素。文本文件在编辑器打开。系统通过窗口接口传递完整路径，文件名可以含空格。

## 浏览器

![LinOS 浏览器打开本地项目站点](../site/assets/browser.png)

`Ctrl+L` 选中地址，`Enter` 打开，`Esc` 取消编辑。`Alt+←/→` 后退或前进，`F5` 刷新，`Alt+Home` 返回主页。使用滚轮、滚动条、方向键、空格和翻页键浏览。

默认页面是 `file:///site/index.html` 或 `file:///site/en.html`。直接输入 `#compile`、`#start` 可跳转到当前文档中的章节。`Ctrl+S` 保存当前响应体到 `/work/downloads`，重名时添加数字前缀。保存 HTML 时不会一并复制外部图片和样式表。

浏览器实现部分 HTML、CSS、PNG、JPEG 和 SVG。没有 JavaScript 引擎。HTTPS 使用 TLS 但跳过证书验证，地址栏和状态栏会提示。仅使用可信的演示内容。`about:home` 可进入内置演示页。

## 终端

`help` 列出命令。`↑/↓` 浏览最近 24 条历史，`Tab` 补全命令名，`←/→`、`Home/End`、`Delete` 编辑输入。`Ctrl+A/E` 移到开头或结尾，`Ctrl+U` 或 `Ctrl+C` 清空当前输入，`Ctrl+L` 清屏。滚轮或翻页键查看最多 256 行记录。

```text
pwd
ls /work
edit /work/hello_self/src/main.lin
files /site
image /site/assets/desktop.png
browser file:///site/index.html#compile
scope
settings
tasks
about
```

## 磁盘与恢复

`build/desktop/` 保存 EFI 和编译好的应用。`build/desktop.img` 是可写的 128 MiB FAT32 磁盘。`just run` 使用当前磁盘。`just demo` 从已构建的应用与模板新建临时盘，不会读取或更新持久工作区。

1. 退出 QEMU 后执行 `just build-all`。仅修改网页或打包内容时可执行 `just build-disk`。
2. 打包器从 `build/desktop.img` 只读迁移文件。如果它尚不存在，则尝试旧版 `build/disk.img`。已有的 `/work` 会完整迁移，用户删除的模板文件不会被重新填入。
3. `/apps`、`/fonts`、`/sysroot`、`/site`、`/examples` 和根目录的 `readme.txt` 属于系统，每次重新打包。其他用户目录及 `/linos.cfg` 随原盘迁移。
4. 打包失败时保留原盘。成功后替换目标并将上一版保存为 `build/desktop.img.previous`。这个备份只保留一版，请单独备份重要工作。
5. `just reset-work` 明确重置整块桌面盘并保留带时间戳的 `.bak`。恢复时先退出 QEMU，将当前镜像复制到其他位置，再将所选备份复制为 `build/desktop.img`。

## 验证与排查

| 场景 | 检查方法 |
| --- | --- |
| 无法开机 | 检查 `just doctor`、KVM 读写权限与 OVMF 文件。GTK 窗口问题可先用 `just run-headless` 区分 |
| 找不到编译器或示波器 | 打开「关于 LinOS」并执行 `ls /apps`。补齐可选源码后运行 `just build-all` |
| 主机单元测试 | 先构建应用，再运行 `just test-all`。装载器测试直接读取 `build/desktop/APPS` 中的归档 |
| 引导自检 | `just run-headless` 在临时引导卷加入 `APPS/TEST.MODE`，结果见 `build/serial.log`。预期的 `FAULT.A` 缺页异常只在此模式或手动运行 `fault` 时出现 |
| 桌面回归 | `just test-desktop` 限制外网访问，用 QMP 发送按键和鼠标事件。第一轮验证编译、错误定位、停止循环、导航、下载和菜单重启。第二轮验证迁移后保留的源码和下载文件，并从菜单关机。QEMU 事件、截图和串口日志在 `build/smoke/` 和 `build/smoke/reboot/` |
| 主页本地预览 | 用 `just check-site` 检查资源及链接。直接用浏览器打开 [中文](../site/index.html) 或 [English](../site/en.html)。页面不依赖远端资源。部署配置见 [Pages 工作流](../.github/workflows/pages.yml) |

## 当前边界

默认目标是 QEMU、一个虚拟 CPU、1 GiB 内存、1280 × 800 GOP。窗口缩放保持应用原始绘图尺寸和比例。键盘输入为 ASCII，编辑器按 UTF-8 字符边界移动，中文字形来自构建时的有限图集。编辑器最多处理 256 KiB 文本，文件管理器复制单个文件的上限为 16 MiB。

图形应用共享同一块系统磁盘。终端前台命令、程序中的阻塞系统调用和长时间编译仍可能增加等待时间。仅运行可信程序。系统磁盘、宿主字体和生成的图集留在本机构建目录内，发布页面只需要 `site/`。
