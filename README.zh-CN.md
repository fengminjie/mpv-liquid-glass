# mpv-liquid-glass 0.1.1

[English](README.md) · [在线 WebGL2 交互预览](https://fengminjie.github.io/mpv-liquid-glass/) · [完整安装指南](INSTALL.md)

这是一个为 **mpv** 开发的 Lua 播放界面，提供 **液态 / 柔雾 / 磨砂** 三种可平滑切换的光学玻璃材质、悬浮播放栏和紧凑型等宽属性面板。液态玻璃通过平滑肩部 Snell 透镜折射弯折边缘画面并映出场景高光，柔雾模式叠加细腻柔焦，磨砂模式则柔化控件下方的背景。

![1080p 实机录制的 mpv-liquid-glass 演示动图，展示液态玻璃边缘折射与磨砂玻璃平滑切换](docs/images/demo.webp)

> 安装前想直接体验光学边缘折射？点击进入 **[在线 WebGL2 交互预览页](https://fengminjie.github.io/mpv-liquid-glass/)**（可直接拖动播放栏与菜单划过地平线，源码见 [docs/index.html](docs/index.html)）。

## 三种玻璃材质对比

在 **更多** 菜单顶部可通过三段玻璃开关直接切换 **液态**（`liquid-glass`）、**柔雾**（`sheer-glass`）与 **磨砂**（`frosted-dark`），并带有平滑材质过渡动画。

| 液态 (`liquid-glass`) | 柔雾 (`sheer-glass`) | 磨砂 (`frosted-dark`) |
| :---: | :---: | :---: |
| ![液态玻璃模式：平滑肩部边缘折射与场景色高光边](docs/images/liquid_glass.webp) | ![柔雾玻璃模式：细腻多尺度柔焦与边缘折射](docs/images/sheer_glass.webp) | ![磨砂玻璃模式：同帧柔和中性漫反射模糊](docs/images/frosted_glass.webp) |

## 一键安装

需先安装支持 `vo=gpu-next` 的 **mpv** 播放器（[获取 mpv](https://mpv.io/installation/)；Windows 用户可直接运行 `winget install -e --id shinchiro.mpv`，下方安装脚本也会在未检测到 mpv 时自动提示一键安装）。

### Windows（PowerShell 一行安装与升级）

```powershell
irm https://raw.githubusercontent.com/fengminjie/mpv-liquid-glass/main/installers/windows.ps1 | iex
```

脚本会自动识别当前目录的 `portable_config`（便携版）或默认装入 `%APPDATA%\mpv`，自动校验 SHA-256，首次安装自动配置推荐预设，已有 `mpv.conf` 时保留用户配置，并自动备份支持一键回滚。

### macOS 与 Linux（一行安装与升级）

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/fengminjie/mpv-liquid-glass/main/installers/unix.sh)"
```

无需提前装好 `mpv`：脚本会自动检测本机是否已安装 `mpv`，未检测到时会自动提示一键安装（macOS 通过 **Homebrew** 自动安装 `mpv`，甚至在未装 Homebrew 时也可一步自动装完；Linux 自动调用 `apt`/`dnf`/`pacman`/`zypper`），同时校验 SHA-256 并保留已有配置。

### 最小必需 `mpv.conf`（保留已有配置时）

```ini
osc=no
vo=gpu-next
border=yes
# Windows / Linux 无边框玻璃标题栏：
title-bar=no
# macOS（替代 title-bar=no，保留原生左上角红黄绿按钮）：
# macos-title-bar-style=hidden
# macos-title-bar-appearance=vibrantDark
# osd-margin-y=42
```

如需离线压缩包安装、按需挑选伴随插件或恢复备份（`.\installers\uninstall.ps1`），请查看 [完整安装指南](INSTALL.md)。

## 核心特性

- **三档实时光学玻璃着色器 (`vo=gpu-next`)**：支持 **液态**（高通透单层平滑肩部折射）、**柔雾**（多尺度高斯柔焦 + 折射）与 **磨砂**（中性漫反射模糊）无缝切换。[玻璃着色器](src/scripts/liquid_glass/glass/liquid-glass.glsl)
- **紧凑型等宽属性面板**：**音轨与字幕**、**画面**、**更多** 三大菜单统一等宽，支持框内定尺寸选项切换（外框宽高不变）、数值悬停微调、单行音量同款色彩滑块与顶部一键还原。
- **跨平台智能字体与定制矢量图标**：默认 `font=auto`，自动识别 `osd-fonts-dir` 下的官方静态 **Noto Sans SC**（与视频字幕字体完全独立），无静态包时自动安全回退系统原生字体；全套圆角线性矢量图标（`\bord0`），底栏集成快捷截图与 1 秒延迟悬停注释，并自带放大字号的 `stats.conf`。
- **统一玻璃界面布局**：
  - **空闲启动舞台** (`home`)：上方居中 88px 液态玻璃 Logo + 极简启动卡片（支持拖拽文件、打开链接与最近播放）。
  - **悬浮播放控制栏** (`default`)：自适应宽度、顶部快捷截图与播放列表、宽窗横轨/小窗竖轨音量控制。
  - **看图模式工具栏** (`glass-image`) 与 **在线链接卡片** (`online`)。
- **严格的五层目录化架构**：核心代码按 Layer 0–4 拆分在 `src/scripts/liquid_glass/` 下，通过共享上下文 `ctx` 协作，预留主题、布局、菜单注入、平台适配与公共 IPC 五大扩展接口。
- **低耦合可选插件集** (`extras/`)：包含 `equalizer`、`video_enhance`、`native_dialogs`、`live_streams`、`smart_space`，全部通过 `user-data/*` 与 `script-message-to` 与主界面通信。
- **安全可回滚安装**：支持安装前预览、SHA-256 防误覆盖校验与自动备份恢复。

## 相关文档

- [扩展接口与 IPC 协议](docs/PLUGIN_API.md)
- [配置项说明 (`liquid_glass.conf`)](docs/USER_OPTS.md)
- [鼠标与快捷键交互](docs/CONTROLS.md)
- [多语言本地化指南](docs/TRANSLATIONS.md)
- [伴随插件说明](extras/README.md) · [配置预设说明](presets/README.md) · [更新日志](CHANGELOG.md)

## 源码与开发

`v0.1.1` 标签和 `mpv-liquid-glass-v0.1.1-source.zip` 包含完整工程。`src/` 是前端源码，`extras/` 是五个伴随插件，`presets/` 与 `installers/` 提供配置和安装入口，`docs/` 包含文档与 WebGL2 交互页，`tests/` 收录 mpv 实机回归场景，`tools/` 提供检查与打包命令，`.github/` 包含 CI 与自动发版流水线。

在仓库根目录使用 Python 3.11 运行以下命令，安装包及其 SHA-256 校验文件会生成在 `dist/`。

```powershell
python tools/verify_repo.py
python tools/build_release.py
```

[架构说明](docs/ARCHITECTURE.md) · [测试说明](docs/TESTING.md) · [贡献与发版指南](CONTRIBUTING.md)

## 开源协议与致谢

界面代码使用 **LGPL v2.1**，基于 mpv OSC、ModernX、ModernZ 和 ModernGlass 开发。随包分发的 Nunito 字体与图标保留各自的许可证。[项目许可证](LICENSE) · [第三方来源与许可证](THIRD_PARTY.md)
