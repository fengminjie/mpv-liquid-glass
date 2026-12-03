# mpv-liquid-glass 0.1.1

[简体中文](README.zh-CN.md) · [Interactive WebGL2 Demo](https://fengminjie.github.io/mpv-liquid-glass/) · [Installation Guide](INSTALL.md)

A Lua interface for **mpv** with three switchable optical glass materials (**Liquid**, **Sheer**, and **Frosted**), a floating playback dock, and compact fixed-width property panels. The Liquid Glass shader bends the playing video around the controls using smooth-shoulder Snell lens refraction and scene-colored Fresnel highlights; Sheer Glass adds subtle multi-scale soft focus; Frosted Glass softens the backdrop into a calm neutral blur.

![Live 1080p mpv-liquid-glass demo showing Liquid Glass refraction and smooth transition to Frosted Glass](docs/images/demo.webp)

> Want to feel the optical edge refraction in your browser before installing? Try the **[Live Interactive Playground](https://fengminjie.github.io/mpv-liquid-glass/)** (drag the dock and menu across the horizon line; source in [docs/index.html](docs/index.html)).

## Three Glass Materials

Switch between **Liquid** (`liquid-glass`), **Sheer** (`sheer-glass`), and **Frosted** (`frosted-dark`) directly from the 3-way glass segmented control in **More** with a smooth optical transition.

| Liquid (`liquid-glass`) | Sheer (`sheer-glass`) | Frosted (`frosted-dark`) |
| :---: | :---: | :---: |
| ![Liquid Glass with smooth-shoulder edge refraction and Fresnel highlights](docs/images/liquid_glass.webp) | ![Sheer Glass with subtle multi-scale soft focus and curved refraction](docs/images/sheer_glass.webp) | ![Frosted Glass with soft neutral diffusion on the exact same frame](docs/images/frosted_glass.webp) |

## Quick Install

Requires an **mpv** build with `vo=gpu-next` support ([Get mpv](https://mpv.io/installation/) — on Windows you can run `winget install -e --id shinchiro.mpv`, or let the Windows installer script offer to install it automatically).

### Windows (PowerShell one-liner — install & update)

```powershell
irm https://raw.githubusercontent.com/fengminjie/mpv-liquid-glass/main/installers/windows.ps1 | iex
```

Automatically detects `portable_config` in the current folder (otherwise installs to `%APPDATA%\mpv`), verifies the SHA-256 checksum, includes presets on fresh setups while preserving existing `mpv.conf` files, and creates a verified rollback backup.

### macOS & Linux (one-liner)

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/fengminjie/mpv-liquid-glass/main/installers/unix.sh)"
```

Automatically checks if `mpv` is installed — if missing, offers to install it in one step via **Homebrew** on macOS (including installing Homebrew itself if needed) or `apt`/`dnf`/`pacman`/`zypper` on Linux, verifies SHA-256, and writes platform-specific presets on fresh setups while preserving existing configs.

### Minimal `mpv.conf` (if keeping your own config)

```ini
osc=no
vo=gpu-next
border=yes
# Windows / Linux borderless glass titlebar:
title-bar=no
# macOS (instead of title-bar=no, keeps native top-left traffic lights):
# macos-title-bar-style=hidden
# macos-title-bar-appearance=vibrantDark
# osd-margin-y=42
```

For offline ZIP installation, selective companion plugins, or one-command rollback (`.\installers\uninstall.ps1`), see the [Installation Guide](INSTALL.md).

## Highlights

- **Real-Time Optical Glass (`vo=gpu-next`)**: Three switchable materials — **Liquid** (crystal clear pass-through with smooth-shoulder thick-bezel refraction), **Sheer** (multi-scale soft focus + refraction), and **Frosted** (calm diffuse blur). [Glass shader](src/scripts/liquid_glass/glass/liquid-glass.glsl)
- **Compact Property Panels & Native Controls**: Equal-width **Audio & subtitles**, **Video**, and **More** panels featuring fixed-frame in-panel selectors, hover value steppers, single-row volume-style color sliders, and top-header Reset actions.
- **Smart Cross-Platform Typography & Vector Icons**: Defaults to `font=auto` — automatically picks up official static **Noto Sans SC** from `osd-fonts-dir` (isolated from video subtitles) with native OS fallback (`Microsoft YaHei UI` / `PingFang SC` / `Noto Sans CJK SC`), paired with custom rounded-linear vector icons (`\bord0`) and enlarged `stats.conf` details.
- **Unified Layouts**:
  - **Idle Home Stage** (`home`): Centered 88px Liquid Glass logo above a clean launch card with Open File (drag-and-drop), Open Link, and Recently Played.
  - **Floating Playback Dock** (`default`): Responsive title bar with quick Screenshot & Playlist actions, seekbar, transport cluster, inline or compact vertical volume slider, and 1.0s tooltip dwell delay.
  - **Image Viewer Bar** (`glass-image`) & **Online Stream Form** (`online`).
- **Modular Directory Plugin Architecture**: Cleanly separated Layers 0–4 under `src/scripts/liquid_glass/` sharing a single runtime `ctx`, plus 5 reserved extension interfaces for themes, layouts, menus, platforms, and IPC.
- **Optional Companion Plugins (`extras/`)**: Decoupled `equalizer`, `video_enhance`, `native_dialogs`, `live_streams`, and `smart_space` scripts connected exclusively via `user-data/*` and `script-message-to`.
- **Safe Reversible Installer**: Preview-first PowerShell installer with SHA-256 verification and automatic backup/rollback.

## Repository

```text
├── src/
│   ├── assets/liquid_glass/        # Idle logo & icon assets
│   ├── fonts/                      # Optional legacy UI font faces (font=auto prefers static Noto Sans SC / OS native)
│   ├── script-opts/                # liquid_glass.conf, liquid_glass-locale.json & stats.conf
│   └── scripts/liquid_glass/       # Modular Layer 0-4 directory plugin
├── extras/                         # Optional decoupled companion plugins
├── presets/                        # Optional hardware-agnostic mpv configs & profiles
├── installers/                     # One-line installers & preview-first rollback scripts
├── docs/                           # Docs, showcase media & WebGL2 interactive playground
├── tests/                          # Native mpv regression scenarios
├── tools/                          # Verification and release packaging
└── .github/                        # CI, release workflow, issue & PR templates
```

## Documentation

- [Plugin & Extension API](docs/PLUGIN_API.md)
- [Configuration Options (`liquid_glass.conf`)](docs/USER_OPTS.md)
- [Controls & Keybindings](docs/CONTROLS.md)
- [Localization Guide](docs/TRANSLATIONS.md)
- [Companion Plugins](extras/README.md) · [Configuration Presets](presets/README.md) · [Changelog](CHANGELOG.md)

## Development

The `v0.1.1` tag and `mpv-liquid-glass-v0.1.1-source.zip` contain the complete project. From the repository root with Python 3.11, run:

```sh
python tools/verify_repo.py
python tools/build_release.py
```

The build writes the installer ZIP and its SHA-256 file under `dist/`. [Contributing and release commands](CONTRIBUTING.md) · [Architecture](docs/ARCHITECTURE.md) · [Testing](docs/TESTING.md)

## License & Credits

The interface code uses **LGPL v2.1** and builds on mpv OSC, ModernX, ModernZ and ModernGlass. The bundled Nunito fonts and icon outlines carry their own licenses. [License](LICENSE) · [Credits and third-party licenses](THIRD_PARTY.md)
