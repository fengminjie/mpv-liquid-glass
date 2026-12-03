# Controls & Keybindings

## Liquid Glass Panel Interactions

- The file button at the top left of the panel opens the Files menu.
- **Playlist Button** (top-right of panel): Opens playlist / folder stack with quick folder browse header.
- **Volume** uses a continuous track next to the mute button when space permits. In a compact window, click the percentage to open the vertical track. The speaker toggles mute. The volume commands assigned to the wheel remain active.
- **Tracks / Subtitle Hub** opens audio and subtitle tracks, Sound Mode, subtitle adjustments, audio delay and audio output. With the sound plugin installed, select Original, Voice, Cinema or Bass Boost to apply and remember it. The menu stays open for auditioning. Original bypasses the gain filter.
- **Video Enhance Hub**: Click to open `enhance` (Super Resolution, Motion Interpolation, inline Brightness / Contrast / Saturation sliders, and Reset Color).
- **More Hub**: Click to open `more` (Liquid / Frosted material toggle, Loop, Shuffle, Keep on Top, Persistent progress bar, Keep controls on pause, Screenshot without glass overlay, Stats, Appearance & Settings).
- On the home screen, **Open file** opens the folder browser, **Open link** accepts a URL, and **Recently played** opens the history.
- The speed button opens an eight-stop track from 0.25× to 2×. The deck reports the actual speed, including externally set values between or beyond the stops. Drag to listen, or use the arrow keys to step. The picker stays open.
- A small white dot marks the current time on seekable media. Click the timeline or drag to preview a time. Releasing seeks once and Escape discards the preview. The volume dot sits on a blue track and changes volume as you drag in the deck, compact popup and More menu. Speed and numeric adjustments use capsule-shaped handles.
- Clearing recent history opens a confirmation showing the entry count. Backspace or Escape returns to the list.

In **More** or **More → Appearance & Settings**, click **Liquid** or **Frosted** on the segmented material toggle (or press Enter when focused) to switch glass materials with a smooth transition.

## Preset Keybindings (`presets/input.conf`)

If you install presets (`.\installers\install.ps1 -IncludePresets -Apply`), the bindings from [presets/input.conf](../presets/input.conf) include:

| Key | Action |
| --- | --- |
| `Ctrl+o` | Open built-in folder browser (`open-menu browse`) |
| `Ctrl+O` | Open native system folder dialog (`native_dialogs/open-folder`) |
| `Ctrl+v` | Play URL or path from clipboard (`native_dialogs/clipboard`) |
| `p` | Open Recent history (`open-menu recent`) |
| `TAB` | Toggle unified workspace panel (`toggle-panel`) |
| `e` | Open or close Sound Mode (`toggle-equalizer-gui`) |
| `Alt+F1` | Enable Anime4K upscale (`video_enhance upscale anime4k`) |
| `Alt+c` | Reset video enhancements (`video_enhance reset`) |
| `n` | Cycle motion interpolation (`video_enhance interp-cycle`) |
| `H` | Cycle HDR tone mapping (`video_enhance tone-mapping`) |
| `Ctrl+S` / `S` | Capture screenshot (`window` / `video`) |

## Menu Keyboard Navigation

The current choice has a silver rounded background with dark text. The blue ring follows keyboard focus. In a list such as Sound Mode, the current choice stays filled as you move to another row. Press Enter to apply that row.

F6 brings keyboard focus to the playback controls or home actions. Up and Down move between controls. On a horizontal track, Left and Right adjust its value. On the vertical volume track, Up and Down adjust the value and Left and Right move focus. Escape returns focus to the video. Tab retains its panel shortcut.

In a picker, Home and End reach the endpoints. Page Up and Page Down move two speed stops or ten numeric steps. Escape during a drag rolls back the preview and keeps the picker open. A subsequent Escape closes it. Backspace returns to the parent menu and restores its focus.

- `UP` / `DOWN`: Move focus between rows
- `RIGHT` / `ENTER` / `KP_ENTER`: Open submenu or activate item
- `LEFT` / `BS`: Return to parent menu
- `DEL`: Remove item from `recent` history (when supported)
- `ESC`: Close active menu (or navigate back when pinned)
