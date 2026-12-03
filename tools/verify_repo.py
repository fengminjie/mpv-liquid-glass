"""CI-ready static integrity validator for mpv-liquid-glass."""
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]

REQUIRED_FILES = [
    "LICENSE",
    "README.md",
    "README.zh-CN.md",
    "CHANGELOG.md",
    "CONTRIBUTING.md",
    "INSTALL.md",
    "THIRD_PARTY.md",
    ".gitignore",
    ".gitattributes",
    ".editorconfig",
    ".github/workflows/ci.yml",
    ".github/workflows/release.yml",
    "docs/index.html",
    "docs/images/demo.webp",
    "docs/images/liquid_glass.webp",
    "docs/images/sheer_glass.webp",
    "docs/images/frosted_glass.webp",
    "docs/ARCHITECTURE.md",
    "docs/TESTING.md",
    "src/script-opts/liquid_glass.conf",
    "src/script-opts/liquid_glass-locale.json",
    "src/script-opts/stats.conf",
    "src/assets/liquid_glass/idle_logo_256.bgra",
    "src/assets/liquid_glass/Nunito-OFL.txt",
    "src/assets/liquid_glass/licenses/Fluent-System-Icons-MIT.txt",
    "src/assets/liquid_glass/licenses/Fluent-System-Icons-NOTICE.txt",
    "src/assets/liquid_glass/licenses/Material-Symbols-Apache-2.0.txt",
    "src/fonts/Nunito-Regular.ttf",
    "src/fonts/Nunito-Medium.ttf",
    "src/fonts/Nunito-SemiBold.ttf",
    "src/scripts/liquid_glass/main.lua",
    "src/scripts/liquid_glass/glass/liquid-glass.glsl",
    "src/scripts/liquid_glass/glass/surface.lua",
    "src/scripts/liquid_glass/glass/acc.lua",
    "src/scripts/liquid_glass/glass/shader.lua",
    "src/scripts/liquid_glass/core/options.lua",
    "src/scripts/liquid_glass/core/platform.lua",
    "src/scripts/liquid_glass/core/math.lua",
    "src/scripts/liquid_glass/core/state.lua",
    "src/scripts/liquid_glass/core/theme.lua",
    "src/scripts/liquid_glass/core/i18n.lua",
    "src/scripts/liquid_glass/core/styles.lua",
    "src/scripts/liquid_glass/core/prefs.lua",
    "src/scripts/liquid_glass/core/events.lua",
    "src/scripts/liquid_glass/data/icon_glyphs.lua",
    "src/scripts/liquid_glass/data/icons.lua",
    "src/scripts/liquid_glass/data/locales.lua",
    "src/scripts/liquid_glass/data/media_fs.lua",
    "src/scripts/liquid_glass/layouts/registry.lua",
    "src/scripts/liquid_glass/layouts/home.lua",
    "src/scripts/liquid_glass/layouts/online.lua",
    "src/scripts/liquid_glass/layouts/default.lua",
    "src/scripts/liquid_glass/layouts/glass_image.lua",
    "src/scripts/liquid_glass/menu/registry.lua",
    "src/scripts/liquid_glass/menu/providers.lua",
    "src/scripts/liquid_glass/menu/renderer.lua",
    "src/scripts/liquid_glass/menu/manager.lua",
    "src/scripts/liquid_glass/ui/idle_logo.lua",
    "src/scripts/liquid_glass/ui/seekbar.lua",
    "src/scripts/liquid_glass/ui/focus.lua",
    "src/scripts/liquid_glass/ui/slider.lua",
    "src/scripts/liquid_glass/ui/elements.lua",
    "src/scripts/liquid_glass/ui/window_controls.lua",
    "src/scripts/liquid_glass/ui/online_form.lua",
    "src/scripts/liquid_glass/api/ipc.lua",
    "extras/equalizer/main.lua",
    "extras/video_enhance/main.lua",
    "extras/native_dialogs/main.lua",
    "extras/live_streams/main.lua",
    "extras/smart_space/main.lua",
    "presets/mpv.conf",
    "presets/input.conf",
    "presets/profiles/windows-d3d11.conf",
    "installers/install.ps1",
    "installers/uninstall.ps1",
    "installers/windows.ps1",
    "installers/unix.sh",
    "tools/build_release.py",
    "tools/verify_install.py",
    "tools/verify_ui.py",
    "tests/support/harness.lua",
    "tests/support/test_hook.lua",
    "tests/plugin_api.lua",
    "tests/unified_panel.lua",
]

FORBIDDEN_PATTERNS = [
    r"\b[a-z]:[/\\]+(?:users|documents and settings)[/\\]+[\w.-]+",
    r"(?<![\w:/])/(?:home|Users)/[\w.-]+/",
    r"modernz-glass\.glsl",
    r"user-data/modernz",
    r"modernz-prefs\.json",
    r"modernz_actions",
    r"mpv_archive",
]

SCAN_DIRS = [".github", "src", "extras", "presets", "installers", "tools", "tests", "docs"]
TEXT_EXTS = {".lua", ".conf", ".json", ".glsl", ".ps1", ".py", ".md", ".yml", ".yaml", ".txt"}


def check_required_files():
    missing = [rel for rel in REQUIRED_FILES if not (ROOT / rel).is_file()]
    if missing:
        raise AssertionError("Missing required files:\n  - " + "\n  - ".join(missing))


def check_json_files():
    for p in ROOT.rglob("*.json"):
        if ".git" in p.parts or ".artifacts" in p.parts or "dist" in p.parts:
            continue
        try:
            json.loads(p.read_text(encoding="utf-8-sig"))
        except Exception as exc:
            raise AssertionError(f"Invalid JSON in {p.relative_to(ROOT)}: {exc}") from exc


def check_forbidden_strings():
    regexes = [(pat, re.compile(pat, re.IGNORECASE)) for pat in FORBIDDEN_PATTERNS]
    hits = []
    targets = [ROOT / d for d in SCAN_DIRS if (ROOT / d).exists()]
    targets += [p for p in ROOT.glob("*.md")]

    self_path = Path(__file__).resolve()
    for base in targets:
        files = [base] if base.is_file() else [f for f in base.rglob("*") if f.is_file()]
        for f in files:
            if f.resolve() == self_path or f.suffix.lower() not in TEXT_EXTS:
                continue
            text = f.read_text(encoding="utf-8", errors="replace")
            for pat, rx in regexes:
                if rx.search(text):
                    hits.append(f"{f.relative_to(ROOT)} matched /{pat}/")
    if hits:
        raise AssertionError("Forbidden personal/legacy strings found:\n  - " + "\n  - ".join(hits))


def check_markdown_links():
    link_rx = re.compile(r"\[[^\]]+\]\(([^)]+)\)")
    md_files = list(ROOT.glob("*.md"))
    for directory in SCAN_DIRS:
        md_files.extend((ROOT / directory).rglob("*.md"))
    broken = []
    for md in md_files:
        text = md.read_text(encoding="utf-8")
        # Strip fenced code blocks so example snippets aren't treated as live links
        stripped = re.sub(r"```.*?```", "", text, flags=re.S)
        for match in link_rx.finditer(stripped):
            raw_target = match.group(1).strip()
            if not raw_target or raw_target.startswith(("http://", "https://", "mailto:", "#")):
                continue
            rel_part = raw_target.split("#", 1)[0]
            if not rel_part:
                continue
            resolved = (md.parent / rel_part).resolve()
            if not resolved.is_relative_to(ROOT) or not resolved.exists():
                broken.append(f"{md.relative_to(ROOT)} -> {raw_target}")
    if broken:
        raise AssertionError("Broken relative markdown links:\n  - " + "\n  - ".join(broken))


def main():
    check_required_files()
    check_json_files()
    check_forbidden_strings()
    check_markdown_links()
    print(json.dumps({
        "status": "ok",
        "required_files": len(REQUIRED_FILES),
        "checks": ["required_files", "json_syntax", "forbidden_strings", "markdown_links"],
    }, indent=2))


if __name__ == "__main__":
    try:
        main()
    except AssertionError as err:
        print(f"VERIFICATION FAILED:\n{err}", file=sys.stderr)
        raise SystemExit(1)
