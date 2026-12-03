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

Copy the **contents** of `src/` into your mpv configuration directory (usually `~/.config/mpv/`). Merge any existing `script-opts` files before copying. Optional plugins go in `scripts/<plugin-name>/`. Enable `osc=no` and `vo=gpu-next` and restart mpv. The native file-dialog companion currently implements Windows dialogs. [Presets](presets/README.md) · [Companion plugins](extras/README.md)

将 `src/` 的内容复制到 mpv 配置目录（通常为 `~/.config/mpv/`），已有的脚本配置请先合并。按需把 `extras/` 下的插件目录放入 `scripts/`，启用上述两项配置并重启 mpv。原生系统文件对话框目前支持 Windows。

## Controls · 使用

During playback, open **More** or **More → Appearance & Settings** to switch between Liquid Glass and Frosted Glass via the segmented toggle. 播放时打开**更多**或**更多 → 外观与偏好**，可通过顶部分段按钮切换液态玻璃与磨砂玻璃。[Controls](docs/CONTROLS.md) · [Options](docs/USER_OPTS.md) · [Third-party notices](THIRD_PARTY.md)
