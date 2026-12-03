# Testing & Verification

## 1. Static Repository & Packaging Checks

From the repository root with Python 3.11, verify required files, JSON syntax, relative Markdown links and the release file list. Git is used when packaging from a checkout.

```powershell
python tools/verify_repo.py
python tools/build_release.py --dry-run
```

## 2. Installer & Rollback Safety Verification

Run the installer verification suite against disposable targets using each available Windows PowerShell edition:

```powershell
python tools/verify_install.py
```

The scenarios cover first-run preview, plugin selection, presets, file hashes, repeat installation, refusal to overwrite edits and rollback of a forced update. To exercise a downloaded installer ZIP, extract it and pass its directory to `--package-root`. The Windows CI job follows this path.

## 3. Live Windows GPU Regression Suites (`vo=gpu-next`)

Requires `mpv.exe` with `gpu-next` support and a sample video. Install Pillow for pixel comparisons. You can create a local 12-second fixture with FFmpeg:

```powershell
python -m pip install Pillow
$sample = Join-Path ([IO.Path]::GetTempPath()) 'mpv-glass-sample.mp4'
ffmpeg -f lavfi -i testsrc2=size=1280x720:rate=24 -t 12 -c:v libx264 -pix_fmt yuv420p $sample
```

Run the desired scenario with that file or supply the path of your own clip:

```powershell
python tools/verify_ui.py --size 960x540  --sample $sample --scenario tests/plugin_api.lua
python tools/verify_ui.py --size 960x540  --sample $sample --scenario tests/home_window.lua
python tools/verify_ui.py --size 960x540  --sample $sample --scenario tests/browser_navigation.lua
python tools/verify_ui.py --size 1280x720 --sample $sample --scenario tests/panel_layout.lua
python tools/verify_ui.py --size 1280x720 --sample $sample --scenario tests/window_adaptation.lua
python tools/verify_ui.py --size 1280x720 --sample $sample --scenario tests/unified_panel.lua
python tools/verify_ui.py --size 640x360  --sample $sample --scenario tests/unified_panel.lua
python tools/verify_ui.py --size 640x360  --sample $sample --scenario tests/speed_grid.lua
python tools/verify_ui.py --size 1920x1080 --sample $sample --scenario tests/speed_grid.lua
python tools/verify_ui.py --size 640x360 --sample $sample --scenario tests/control_workflows.lua
python tools/verify_ui.py --size 1920x1080 --sample $sample --scenario tests/control_workflows.lua
python tools/verify_ui.py --size 1280x720 --sample $sample --scenario tests/material_surface.lua
$materialCapture = '<material_surface_artifact_directory>'
python tools/verify_material.py $materialCapture --out (Join-Path $materialCapture 'measurements.json')
python tools/verify_ui.py --size 1280x720 --sample $sample --scenario tests/glass_edge.lua
python tools/verify_ui.py --size 640x360  --sample $sample --scenario tests/glass_edge.lua
```

`tools/verify_ui.py` stages an isolated temporary config directory, injects [tests/support/test_hook.lua](../tests/support/test_hook.lua) alongside shared scenario helpers in [tests/support/harness.lua](../tests/support/harness.lua), runs companion scripts from `extras/`, spins up a local HTTP fixture server on an ephemeral port, writes structured results under `.artifacts/` (gitignored), and fails on any Lua runtime tracebacks or assertion failures.

> **Note:** On locked Windows desktop sessions, optional `PIL.ImageGrab` desktop captures inside `tools/window_geometry.py` may report a capture error even while mpv window rendering and `screenshot-to-file` succeed normally.

The unified panel scenario opens the settings through the playback controls and tests the segmented Liquid / Frosted material switcher, accessibility toggles, keyboard navigation, and the Sound Mode submenu with parent navigation. It captures both materials on the same paused frame, and verifies subtitle clearance and restoration when the user changes the track and position in the same input cycle. The home window scenario checks that the capsule encloses the window buttons and that loading, cancel and playback transitions work at both desktop and portrait sizes.

The playback-controls scenario in `tests/speed_grid.lua` exercises the eight-stop speed track, external values and conflicting writes, single-commit seeking, subtitle delay, theme rollback, keyboard focus, long titles and a fullscreen round trip. It checks the circular timeline marker at rest and at both endpoints, off-centre presses, hover enlargement and the inline volume dot. The control workflows also check the compact and menu volume dots, independent mute, all four sound modes, their saved values, and preservation of other audio filters. The material-surface scenario captures flat light and dark SDR frames with text visible and hidden, using both materials and both render paths.

The same speed scenario checks the font sizes and faces used by filenames, time, speed, compact volume and the language button. The runner inspects libass font-selection logs for all three bundled Nunito faces. With the optional window title enabled, the scenario expands a media-title template, checks that a short mixed-script filename fits and verifies that a longer title ends in an ellipsis before the window controls.

The [glass edge scenario](../tests/glass_edge.lua) sweeps the pointer across a paused deck over video, across a letterbox boundary and entirely in the margin. It checks both edges, the default menu light, the ASS fallback, frosted glass and reduced motion. With the pointer parked, a warm and a cool patch exchange places just above the deck. Hiding the controls confirms that the underlying pixels at the sampling points stay constant. The visible rim must swap colours while the letterbox stays steady. A playing black frame must also stay steady. A paused grid checks optical displacement inside the glass against an exterior control region. The results and media times are in `report.json`. Each run uses its own watch-later directory so synthetic clips begin at the same frame on repeat runs.

The same scenario sets each material to 100% transparency through Appearance and pauses on fine grey stripes. It measures stripe contrast in clear space between the transport rows and inside the speed menu. Liquid Glass must retain at least 65% of the bare stripe contrast in each region. Frosted Glass must retain less than 25%. The samples use the 10th and 90th percentile grey levels and record Michelson contrast in `body_contrast`.

The pixel check requires Pillow. It samples selected and unselected labels, selection fills, percentage readouts, tick labels, focus rings and handles against their surrounding surface. It verifies the 30 × 16 handle, the blue filled segment and the clearance to the 100% readout. Paired captures of the playback deck measure ten icons and two readouts across both materials, render paths and background levels. Time and speed must reach 4.5∶1 and icons must reach 3∶1. The longest visible icon edge and the offsets from the button centre are measured in OSD units. The control workflows also sample the pixels of the compact volume button when closed and pinned, and of the More button when an open speed picker moves into overflow.
