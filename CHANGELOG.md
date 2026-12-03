# Changelog

All notable changes to **mpv-liquid-glass** are documented in this file.

## [0.1.1] - 2026-12-04

Cross-platform macOS compatibility & polish release (Beta on macOS).

### Fixed & Improved
- **macOS Window Controls & Titlebar (`window_controls.lua`, `presets/mpv.conf`)**: Scoped Windows-only `title-bar=no` and `window-corners=round` to `[win]`; configured `[macos]` with `macos-title-bar-style=hidden`, `macos-title-bar-appearance=vibrantDark`, `osd-margin-y=42` (clear of native top-left traffic lights), and `gpu-api=auto`. Automatically hides duplicate Windows-style minimize/maximize/close buttons on macOS when native traffic lights are active while keeping the top-right language/pin pill.
- **macOS Native Dialogs & Paths (`extras/native_dialogs/`, `core/platform.lua`, `extras/live_streams/`)**: Implemented native macOS `osascript` file/folder/subtitle/audio pickers and `clipboard/text` + `pbpaste` clipboard opener; mapped macOS standard media directory to `~/Movies`; added macOS/Linux `streamlink` path discovery (including `/opt/homebrew/bin/streamlink`).
- **Unix Installer & Shortcuts (`installers/unix.sh`, `.gitattributes`, `presets/input.conf`, `stats.conf`)**: Converted `unix.sh` to strict LF (`*.sh text eol=lf`), added `~/Library/Application Support/mpv` detection plus `stats.conf` & `input.conf` installation, added macOS `Meta+` (`Cmd+`) shortcut bindings, and removed hardcoded font name from `stats.conf` so macOS uses native `PingFang SC`.

## [0.1.0] - 2026-12-03

Initial public open-source release of **mpv-liquid-glass**.

### Highlights
- **Three Optical Glass Materials (`liquid-glass` / `sheer-glass` / `frosted-dark`)**: Real-time GLSL backdrop shader (`liquid-glass.glsl`) on `vo=gpu-next` with smooth-shoulder thick-bezel Snell refraction, scene-colored Fresnel highlights, pre-specular Adaptive Contrast Control (`acc.lua`), and multi-scale soft-focus / frosted blur. Switch smoothly via the 3-way glass segmented control (**Liquid / Sheer / Frosted**) in **More**.
- **Unified Compact Property Panels**:
  - Equal-width (`268px`) **Audio & subtitles**, **Video**, and **More** panels with consistent typography, 44px rows, and content-fitted height.
  - **Fixed-frame in-panel selectors** (zero width/height bounce), **hover value steppers** (`< value >` with click, horizontal drag, wheel, keyboard, and double-click reset), **single-row volume-style color sliders** (Brightness / Contrast / Saturation), and **top-header Reset buttons** (`还原` / `Reset`).
- **Typography & Iconography**:
  - Smart UI font resolution (`font=auto`) preferring official static **Noto Sans SC** via `osd-fonts-dir` (skipping incompatible variable fonts in `libass`) with native OS fallback (`Microsoft YaHei UI` / `PingFang SC` / `Noto Sans CJK SC`), strictly isolated from video subtitle fonts.
  - Complete custom rounded-linear (`stroke=2`, `\bord0`) vector icon set (`icon_glyphs.lua`), dock-integrated Screenshot button next to Playlist, 1.0s hover dwell delay on button/menu tooltips, and readable `stats.conf` (`font_size=16`) for **Details**.
- **Unified Layouts**:
  - **Idle Home Stage** (`home`): Centered 88px Liquid Glass logo floating above a clean launch card with Open File (plus drag-and-drop hint), Open Link, and Recently Played.
  - **Floating Playback Dock** (`default`): Responsive title bar with Screenshot & Playlist actions, seekbar with circular thumb preview, solid playback transport cluster, inline/compact vertical volume slider, speed picker, and auto-pruning at compact window sizes.
  - **Image Viewer Bar** (`glass-image`) & **Online Stream Card** (`online`).
- **Modular Directory Plugin Architecture**: Strictly layered Lua package (`src/scripts/liquid_glass/`) across Layer 0–4 sharing a single runtime `ctx` table, bilingual (`zh` / `en`) localization, and clean `liquid_glass` namespacing (`scripts/liquid_glass/`, `script-opts/liquid_glass.conf`, `script-opts/liquid_glass-locale.json`, `script-opts/stats.conf`, `~~/liquid-glass-prefs.json`, `user-data/liquid-glass/*`).
- **Optional Companion Plugins (`extras/`)**: Decoupled `equalizer`, `video_enhance`, `native_dialogs`, `live_streams`, and `smart_space`.
- **Presets & Safe Installers**: Hardware-agnostic `presets/` and preview-first PowerShell/Unix installers (`installers/`) with SHA-256 verification and automatic backup/rollback.
- **Developer & CI Tooling**: Static integrity validator (`tools/verify_repo.py`), deterministic release packager (`tools/build_release.py`), installer safety suite (`tools/verify_install.py`), live GPU UI regression tests (`tests/`), and GitHub Actions CI.

### Reserved Extension Interfaces
1. **Theme Registry (`core/theme.lua`)**: Register and hot-switch visual token palettes via Lua or IPC (`register-theme`, `set-theme`).
2. **Layout Registry (`layouts/registry.lua`)**: Plug in custom viewport layouts without touching core event dispatch.
3. **Menu & Item Registry (`menu/registry.lua`)**: Register custom menu providers and inject custom actions/toggles into `files`, `tracks`, `enhance`, or `more`, or open standalone menus via `open-custom-menu`.
4. **Platform Adapter (`core/platform.lua`, `extras/native_dialogs/`)**: Clean OS isolation layer for Windows, macOS, and Linux paths/roots/system dialogs.
5. **Public IPC Contract (`api/ipc.lua`)**: Versioned `user-data/liquid-glass/*` properties and documented `script-message-to liquid_glass` endpoints.
