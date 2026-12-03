# Install mpv-liquid-glass · 安装指南

Install an mpv build with `vo=gpu-next` support. Extract the ZIP and open a terminal in the directory containing `src/` and `installers/`. [Get mpv](https://mpv.io/installation/)

先安装支持 `vo=gpu-next` 的 mpv 播放器。完整解压 ZIP，在同时包含 `src/` 和 `installers/` 的目录打开终端。

## Windows

**Online one-liner (recommended) · 一行在线安装（推荐）**：

```powershell
irm https://raw.githubusercontent.com/fengminjie/mpv-liquid-glass/main/installers/windows.ps1 | iex
```

**Offline ZIP installation · 离线解压安装**：

For a fresh configuration, preview the files, then apply the same selection. 首次安装可先预览，再安装界面、五个伴随插件和推荐预设。

```powershell
.\installers\install.ps1 -IncludePresets
.\installers\install.ps1 -IncludePresets -Apply
```

> If Windows blocks running local `.ps1` scripts, prepend `powershell -ExecutionPolicy Bypass -File` (e.g. `powershell -ExecutionPolicy Bypass -File .\installers\install.ps1 -IncludePresets -Apply`). 如遇系统禁止运行本地脚本，请在命令前加上 `powershell -ExecutionPolicy Bypass -File`。

For an existing configuration, run the commands below and enable `osc=no` and `vo=gpu-next` in your own `mpv.conf`. The installer checks existing files before writing. 已有配置可自行设置上述两项，运行以下命令保留自己的预设。

```powershell
.\installers\install.ps1
.\installers\install.ps1 -Apply
```

Use `-Extras none` for the core interface or `-Extras 'equalizer,smart_space'` for selected plugins. For a portable installation, add `-Target 'E:\mpv\portable_config'` to the preview and install commands. Restart mpv after installation. 可按需选择插件，便携版可指定配置目录。安装后重启 mpv。

The default target is `%APPDATA%\mpv`. Backups are stored under `%LOCALAPPDATA%\mpv-liquid-glass`. To restore the last installation backup, run the following command. 如需恢复上次安装前的文件，从解压目录运行以下命令。

```powershell
.\installers\uninstall.ps1
```

## macOS and Linux

**Online one-liner (recommended) · 一行在线安装（推荐）**：

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/fengminjie/mpv-liquid-glass/main/installers/unix.sh)"
```

No need to pre-install `mpv`: if `mpv` is missing, the script offers to install it automatically via **Homebrew** on macOS (including installing Homebrew itself if absent) or `apt`/`dnf`/`pacman`/`zypper` on Linux. It automatically detects `~/.config/mpv` (Homebrew / Linux), `~/Library/Application Support/mpv` (macOS `.app` bundle), Flatpak, or `./portable_config`, verifies SHA-256, installs the core UI + companion plugins + `stats.conf`, and writes default `mpv.conf` / `input.conf` on fresh setups while preserving existing user configs. Native system file/folder/clipboard dialogs are supported on both **Windows** (WinForms) and **macOS** (`osascript` / `pbpaste`).

无需提前手动安装 `mpv`：若本机未检测到 `mpv`，脚本会自动提示一键安装（macOS 通过 **Homebrew** 安装 `mpv`，未装 Homebrew 时也会询问是否一并自动装完；Linux 自动调用系统包管理器）。随后自动识别 `~/.config/mpv`、`~/Library/Application Support/mpv`、Flatpak 或便携目录，校验 SHA-256，保留用户已有配置，并已同时支持 **Windows** 与 **macOS** 原生系统文件/文件夹/剪贴板弹窗。

**Manual ZIP installation · 离线手动安装**：

Copy the **contents** of `src/` into your mpv configuration directory (usually `~/.config/mpv/`). Merge any existing `script-opts` files before copying. Optional plugins go in `scripts/<plugin-name>/`. Enable `osc=no` and `vo=gpu-next` (on macOS also add `macos-title-bar-style=hidden` and `osd-margin-y=42`) and restart mpv. [Presets](presets/README.md) · [Companion plugins](extras/README.md)

## Optional: Official Static Noto Sans SC Font (Windows) · 可选：配置官方静态 Noto Sans SC 字体

By default (`font=auto`), macOS automatically uses native **PingFang SC** and Windows falls back cleanly to **Microsoft YaHei UI**. If you want the exact **Noto Sans SC** UI typography on Windows without affecting video subtitles:

1. Download unmodified official static `NotoSansSC-Regular.otf`, `NotoSansSC-Medium.otf`, and `NotoSansSC-Bold.otf` (plus `LICENSE` / `OFL.txt`) from [`notofonts/noto-cjk` (`Sans/SubsetOTF/SC`)](https://github.com/notofonts/noto-cjk/tree/main/Sans/SubsetOTF/SC) into `<mpv-config>/osd-fonts/`. *(Note: avoid the variable font `NotoSansSC-VF.ttf`, which renders as Thin 100 in Windows `libass`; `font=auto` skips variable fonts automatically.)*
2. Add `osd-fonts-dir=~~/osd-fonts` to your `mpv.conf` (UI-only; does not alter `sub-font`).

默认 `font=auto` 在 macOS 自动匹配系统原生 **苹方（PingFang SC）**，Windows 自动回退 **微软雅黑 UI**。如希望在 Windows 上体验完整的 **Noto Sans SC**（且完全不影响视频字幕字体）：从官方 [`notofonts/noto-cjk` (`Sans/SubsetOTF/SC`)](https://github.com/notofonts/noto-cjk/tree/main/Sans/SubsetOTF/SC) 下载静态版 `NotoSansSC-{Regular,Medium,Bold}.otf` 放入 `<mpv配置目录>/osd-fonts/`，并在 `mpv.conf` 中添加 `osd-fonts-dir=~~/osd-fonts` 即可（请勿使用可变字体 `NotoSansSC-VF.ttf`，Windows `libass` 不支持其字重轴，程序已自动跳过）。

## Controls · 使用

During playback, open **More** to switch between **Liquid**, **Sheer**, and **Frosted** glass materials via the 3-way segmented control. 播放时打开**更多**菜单，可通过顶部三段开关平滑切换**液态 / 柔雾 / 磨砂**三种玻璃材质。[Controls](docs/CONTROLS.md) · [Options](docs/USER_OPTS.md) · [Third-party notices](THIRD_PARTY.md)
