# Plugin & Extension API

**mpv-liquid-glass** exposes five reserved extension interfaces so new themes, layouts, companion features, menu entries, and OS integrations can be built without modifying core rendering or event loops.

## 1. Public IPC Contract & Observable State (`api/ipc.lua`)

### Read-Only `user-data/liquid-glass/*` Properties

External mpv scripts can observe these properties at runtime (`mp.observe_property`):

| Property | Values / Example | Description |
| --- | --- | --- |
| `user-data/liquid-glass/version` | `"0.1.0"` | UI framework semantic version |
| `user-data/liquid-glass/language` | `"zh"`, `"en"`, `"default"` | Active UI locale |
| `user-data/liquid-glass/theme` | `"liquid-glass"`, custom name | Active visual token theme |
| `user-data/liquid-glass/material` | object | Resolved background opacity (0–100), BGR colors, edge opacity, refraction and accessibility flags for companion panels |
| `user-data/liquid-glass/layout` | `{ name, resx, resy, panel, wc_bottom }` | Active viewport layout name (`"home"`, `"online"`, `"default"`, `"glass-image"`) and panel geometry table |

### Core Script Messages (`script-message-to liquid_glass ...`)

- `osc-visibility <mode> [no_osd]` / `osc-show` / `osc-hide`
- `open-menu <kind>` (`files`, `recent`, `browse`, `drives`, `tracks`, `enhance`, `more`, `settings`, `playlist`, `audio`, `sub`, `chapter`, `speed`, `audio-device`)
- `close-menu`
- `toggle-panel`
- `online-input`
- `home-primary`
- `toggle-language`
- `screenshot [subtitles|video]` (temporarily suspends the glass backdrop shader during capture)

---

## 2. Menu & Item Registry (`menu/registry.lua`)

External scripts can inject entries into built-in menus (`files`, `tracks`, `enhance`, `more`) or launch custom menus over IPC.

### Inject Menu Item

```lua
local payload = utils.format_json({
    id = "my_plugin_toggle",
    section = "more",              -- "files" | "tracks" | "enhance" | "more"
    label = "Sample Action",
    label_zh = "示例功能",
    icon = "menu_link",            -- Built-in icon key or UTF-8 glyph
    toggle_prop = "pause",         -- Optional boolean mpv property for toggle switch sync
    meta_prop = "speed",           -- Optional property shown on trailing metadata column
    order = 120,                   -- Sort priority within extension group
    command = { "cycle", "pause" } -- String command or argv array
})
mp.commandv("script-message-to", "liquid_glass", "register-menu-item", payload)
```

Remove an injected item at any time:

```lua
mp.commandv("script-message-to", "liquid_glass", "unregister-menu-item", "my_plugin_toggle")
```

### Open Custom Menu (`open-custom-menu`)

```lua
local payload = utils.format_json({
    title = "Custom Menu",
    items = {
        { label = "First Entry", meta = "1", command = "show-text Hello" },
        { label = "Toggle Flag", toggle = true, active = true, command = "cycle pause" },
    },
})
mp.commandv("script-message-to", "liquid_glass", "open-custom-menu", payload)
```

In Lua modules inside `src/scripts/liquid_glass/`, call `ctx.menu_reg.register_provider(kind, builder_fn)` to register an entire dynamic menu kind.

---

## 3. Theme Registry (`core/theme.lua`)

Register a new palette and switch at runtime via IPC or Lua:

```lua
mp.commandv("script-message-to", "liquid_glass", "register-theme", utils.format_json({
    name = "midnight-cyan",
    tokens = {
        accent_color = "#00FFFF",
        aurora_primary = "#0EA5E9",
        aurora_secondary = "#22D3EE",
        aurora_glow = "#0284C7",
        primary_btn_bg = "#164E63",
        highlight_color = "#E0F2FE",
    },
}))
mp.commandv("script-message-to", "liquid_glass", "set-theme", "midnight-cyan")
```

---

## 4. Layout Registry (`layouts/registry.lua`)

Built-in layouts (`home`, `online`, `default`, `glass-image`) are registered in `main.lua` via `ctx.layout_reg.register(name, builder_fn)`. Third-party builds or forks can add custom layout builders cleanly and select them using `layout=<name>` in `liquid_glass.conf`.

---

## 5. Platform Adapter (`core/platform.lua` & `extras/native_dialogs/`)

All OS differences (home folders, drive roots, path normalization, cache locations) reside in [core/platform.lua](../src/scripts/liquid_glass/core/platform.lua). System pickers live separately in [extras/native_dialogs/main.lua](../extras/native_dialogs/main.lua) with an adapter dispatch table (`windows` implemented via PowerShell WinForms; `darwin` and `linux` stubs ready for `osascript` / `zenity` / `kdialog`).
