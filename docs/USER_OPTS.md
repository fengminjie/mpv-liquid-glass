# Configuration Options (`script-opts/liquid_glass.conf`)

Place configuration overrides inside `<mpv-config>/script-opts/liquid_glass.conf`. Values edited through the in-app **Appearance & Settings** menu are saved to `~~/liquid-glass-prefs.json` and automatically re-applied on startup.

See [src/script-opts/liquid_glass.conf](../src/script-opts/liquid_glass.conf) for the complete annotated defaults. Key sections are summarized below.

## General, Layout & Localization

| Option | Default | Description |
| --- | --- | --- |
| `language` | `zh` | UI locale (`zh`, `en`, `default`, or a key from `liquid_glass-locale.json`) |
| `theme` | `liquid-glass` | Active registered glass theme name |
| `layout` | `default` | Playback toolbar layout (`default` or custom registered layout) |
| `icon_theme` | `fluent` | Icon family (`fluent`, `material`) |
| `font` | `Nunito` | UI family for both materials. Set a family name to use your own font, or `auto` to follow a named mpv `osd-font`. With the generic OSD default, `auto` uses Nunito. |
| `idlescreen` | `yes` | Show idle Home stage when no media is loaded |

The player ships Nunito 3.602 Regular, Medium and SemiBold in its local `fonts/` directory. Numbers have equal advances within each weight. Labels use the operating system's glyph fallback for Chinese. The ten-second seek arrows contain their own vector numerals. [Nunito source](https://github.com/google/fonts/tree/main/ofl/nunito) · [Font license](../src/assets/liquid_glass/Nunito-OFL.txt)

## Liquid Glass Visuals & Accessibility

| Option | Default | Description |
| --- | --- | --- |
| `glass_shadow` | `yes` | Drop shadow beneath floating glass panels and menus |
| `glass_blur` | `yes` | Attach real-time GLSL backdrop blur (`liquid-glass.glsl`, requires `vo=gpu-next`) |
| `glass_refraction` | `yes` | Enable 3D convex-squircle Snell lens refraction inside the backdrop shader |
| `glass_liquid_merge` | `yes` | Smooth-min liquid fusion between adjacent dock surfaces (panel + volume capsule) |
| `glass_cursor_light` | `no` | Liquid Glass takes its rim colour and intensity from nearby video pixels. Enabling this option also tilts the light slightly on floating menus. |
| `glass_reduce_transparency` | `no` | Higher-opacity frosted glass surface for readability |
| `glass_increase_contrast` | `no` | High-contrast dark tint and brighter rim stroke |
| `glass_acc` | `yes` | Adaptive Content Contrast (ACC): post-glass GPU local legibility protection inside content zones (preserves bezel optics) |
| `glass_acc_pixel_guard` | `yes` | SDR soft-knee per-pixel highlight guard inside ACC content zones |
| `glass_acc_micro_frost` | `yes` | Adaptive post-glass micro-frosting triggered only on high-texture content zones |
| `reduce_motion` | `no` | Disable spring hover scaling and animated transitions |
| `panel_radius` | `24` | Corner radius (virtual OSD px) of the floating control panel |
| `panel_margin` | `18` | Screen-edge inset (virtual OSD px) |
| `panel_max_width` | `600` | Maximum panel width (`0` to span full viewport minus margins) |

## Built-in Materials

Open **More** or **More → Appearance & Settings** and click the segmented **Liquid / Frosted** control to switch between built-in glass materials with a smooth animated transition. Accessibility options (`glass_reduce_transparency`, `glass_increase_contrast`) enforce a denser surface while preserving your saved material selection.

| Material | Theme ID | Default transparency | Appearance |
| --- | --- | --- | --- |
| Liquid Glass / 液态玻璃 | `liquid-glass` | 94% | Clear transmission across the surface, gentle magnification in the centre and stronger refraction at the rounded edge |
| Frosted Glass / 磨砂玻璃 | `frosted-dark` | 48% | Neutral diffuse backdrop, fine outline, no lens or dispersion |

The renderer sizes the lens from the corner radius and the short side of each surface. The liquid dock and menus sample the full-resolution picture through the face and curved edge, and nearby light colours the rim. Frosted Glass diffuses the picture across the surface. Preferences are stored in `~~/liquid-glass-prefs.json` (a saved legacy Aurora or Clear Light selection opens Liquid Glass).

## Behavior, Timing & Progress

| Option | Default | Description |
| --- | --- | --- |
| `visibility` | `auto` | Panel visibility mode (`never`, `auto`, `always`) |
| `hidetimeout` | `1500` | Auto-hide delay in milliseconds |
| `keep_with_cursor` | `yes` | Keep controls visible while cursor hovers interactive area |
| `deadzonesize` | `0.75` | Normalized vertical deadzone fraction |
| `osc_on_seek` | `yes` | Briefly reveal controls on seek |
| `osc_on_start` | `both` | Reveal controls on file start (`none`, `bottom`, `top`, `both`) |
| `showonpause` | `yes` | Keep or show controls when paused |
| `keeponpause` | `no` | Pin bar on pause (`no`, `bottombar`, `both`) |
| `persistent_progress` | `no` | Render thin persistent progress bar along bottom edge when OSC hides |
| `menu_max_items` | `11` | Maximum visible rows before scrolling inside popup menus |
| `playlist_thumbnails` | `yes` | Display cover thumbnails inside playlist/folder menus when `thumbz` is present |
