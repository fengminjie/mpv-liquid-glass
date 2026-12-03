# Companion Plugins (`extras/`)

Each subdirectory under `extras/` is an independent, opt-in mpv directory plugin that works cleanly alongside `liquid_glass` via `script-message` and `user-data/*` contracts.

| Plugin | Purpose | Integration Contract |
| --- | --- | --- |
| `equalizer/` | Four sound modes with immediate audition and automatic recall from `~~/sound-mode.json` | Publishes `user-data/equalizer/sound-modes`. Accepts `set-sound-mode` with `Flat`, `Vocal`, `Cinema` or `BassBoost`, along with the original open/close and channel messages |
| `video_enhance/` | Upscale shader presets (`Anime4K`, `FSRCNNX`, `Sharpen`), VFI interpolation, HDR tone-mapping | Publishes `user-data/video-enhance/upscale` & `interp`; preserves unrelated shaders like `liquid-glass.glsl` |
| `native_dialogs/` | System file/folder/subtitle/audio pickers & clipboard open | Platform adapter table (`windows` implemented; `darwin`/`linux` extensible stubs) |
| `live_streams/` | Pre-ytdl live stream URL resolver (`Bilibili Live`, `Douyin Live`, `Douyu`, `Huya`) via `streamlink` with `yt-dlp` fallback and optional cookies | Configured via `script-opts/live_streams.conf`; publishes `user-data/liquid-glass/online-error` on failure |
| `smart_space/` | Context-aware `Space` key: opens file browser on idle home, toggles pause during playback | Sends `script-message-to liquid_glass home-primary` |

## Installation

Using the Windows installer (all extras enabled by default):

```powershell
.\installers\install.ps1 -Apply
```

Or select specific plugins:

```powershell
.\installers\install.ps1 -Extras 'equalizer,video_enhance' -Apply
```

Or copy any plugin directory manually into `<mpv-config-dir>/scripts/<plugin-name>/`.
