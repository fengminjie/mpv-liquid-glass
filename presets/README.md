# Configuration Presets (`presets/`)

Optional, hardware-agnostic mpv configuration templates tuned to complement `mpv-liquid-glass`.

- `mpv.conf`: Cross-platform base settings (`osc=no`, borderless rounded window on Windows, top-left OSD placement, `watch-later-options-remove` guards, `blend-subtitles=no`, and `[win]` / `[linux]` / `[macos]` GPU profiles).
- `input.conf`: Keybindings mapped to `liquid_glass`, `equalizer`, `video_enhance`, and `native_dialogs`.
- `profiles/windows-d3d11.conf`: Optional Windows `gpu-next` + `d3d11` profile with HDR-to-SDR spline tone-mapping, debanding, and native 4K efficiency switching.

You can install these automatically with:

```powershell
.\installers\install.ps1 -IncludePresets -Apply
```

Or copy only the parts you want into your existing `mpv.conf` / `input.conf`.
