# Contributing to mpv-liquid-glass

Thank you for helping improve **mpv-liquid-glass**!

## Development Principles

1. **Preserve Strict Layer Boundaries**
   Follow the dependency direction described in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md):
   `Layer 0 (data/core utilities) -> Layer 1 (state/theme/i18n/prefs) -> Layer 2 (glass/ui primitives) -> Layer 3 (layouts/menus) -> Layer 4 (events/ipc)`.
   Lower layers must never `require` higher layers.

2. **Extend via Reserved Interfaces**
   Before modifying core render/event code, check whether your feature belongs in one of the 5 extension interfaces documented in [docs/PLUGIN_API.md](docs/PLUGIN_API.md) or as an optional plugin under `extras/`.

3. **Keep Companion Plugins Decoupled**
   Plugins under `extras/` must communicate with `liquid_glass` only through `user-data/liquid-glass/*` properties and `mp.commandv("script-message-to", "liquid_glass", ...)`. Never depend on internal files in `src/scripts/liquid_glass/`.

4. **Platform Hygiene**
   Keep hardware-specific tuning out of `src/`, avoid hardcoding personal paths or local machine directories, and place OS-specific filesystem/dialog behavior behind `core/platform.lua` or `extras/native_dialogs/`.

5. **Licensing**
   Project code uses the GNU Lesser General Public License v2.1. When adding third-party assets, include the upstream license and update the credits. [Project license](LICENSE) · [Third-party notices](THIRD_PARTY.md)

## Submitting Changes

Run static integrity checks and installer verification locally before opening a pull request:

```powershell
python tools/verify_repo.py
python tools/build_release.py --dry-run
python tools/verify_install.py
```

If you have Windows `mpv.exe` (`vo=gpu-next`) available, also run the live UI regression suite described in [docs/TESTING.md](docs/TESTING.md).

## Packaging a tagged release

From a checkout of the version tag, build the installer from its tracked runtime files and export the full Git tree for contributors. The installer also builds from an extracted source ZIP with Python 3.11. For version 0.1.0 run:

```powershell
python tools/build_release.py --version 0.1.0
git archive --format=zip --prefix=mpv-liquid-glass-0.1.0/ --output=dist/mpv-liquid-glass-v0.1.0-source.zip v0.1.0
```

`dist/` holds the installer ZIP, its SHA-256 checksum and the source ZIP. The installer includes the installation guide as its root `README.md`. [Installation guide](INSTALL.md)
