# Architecture

**mpv-liquid-glass** is structured as a modular directory plugin (`scripts/liquid_glass/main.lua`) modeled on mature single-responsibility mpv Lua architectures (`uosc`-style shared `ctx` initialization without global state leakage).

## Module Layering

Dependencies flow strictly downward from **Layer 4 -> Layer 0**. Lower layers must never `require` higher layers.

```text
+-------------------------------------------------------------------+
| Layer 4: Runtime Entry & Contracts                                |
|   main.lua   core/events.lua   api/ipc.lua                        |
+-------------------------------------------------------------------+
| Layer 3: Composition, Layouts & Menus                             |
|   layouts/{registry,home,online,default,glass_image}.lua          |
|   menu/{registry,providers,renderer,manager}.lua                  |
+-------------------------------------------------------------------+
| Layer 2: Glass Rendering & UI Primitives                          |
|   glass/{surface,acc,shader,liquid-glass.glsl}                    |
|   ui/{idle_logo,seekbar,focus,slider,elements,window_controls,    |
|       online_form}.lua                                            |
+-------------------------------------------------------------------+
| Layer 1: Runtime State, Theme, i18n, Styles, Preferences          |
|   core/{state,theme,i18n,styles,prefs}.lua   data/icons.lua       |
+-------------------------------------------------------------------+
| Layer 0: Pure Data, Math, Options & Platform Adapter              |
|   core/{options,math,platform}.lua                                |
|   data/{icon_glyphs,locales,media_fs}.lua                         |
+-------------------------------------------------------------------+
```

## Initialization Sequence (`main.lua`)

1. Disables mpv's built-in OSC (`osc=no`).
2. Prepends `mp.get_script_directory()` to `package.path`.
3. Builds the shared `ctx` table containing mpv bindings, utility modules, runtime state, and option defaults.
4. Loads Layers 0 -> 4 sequentially.
5. Parses `script-opts/liquid_glass.conf` via `mp.options.read_options(ctx.user_opts, "liquid_glass", ...)`, loads persistent overrides from `~~/liquid-glass-prefs.json`, initializes shaders/styles, and binds input zones.
6. Optionally loads `api.test_hook` via `pcall` when staged by automated test harnesses (`tests/support/test_hook.lua` — never shipped in release packages).

## Directory Responsibilities

- [src/](../src): Standalone Liquid Glass UI framework (`scripts/liquid_glass/`, `script-opts/`, `assets/liquid_glass/`, `fonts/`).
- [extras/](../extras): Independent optional companion plugins (`equalizer`, `video_enhance`, `native_dialogs`, `live_streams`, `smart_space`) communicating exclusively through mpv `user-data/*` and `script-message-to`.
- [presets/](../presets): Hardware-agnostic `mpv.conf`, `input.conf`, and optional `profiles/windows-d3d11.conf`.
- [installers/](../installers): Reversible Windows install/uninstall scripts with SHA256 drift detection.
- [tools/](../tools) & [tests/](../tests): CI validation, release zip packaging, and live mpv GPU regression suites.
