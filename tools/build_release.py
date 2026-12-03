"""Build the installer ZIP from a Git checkout or an extracted source release."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PACKAGE_DIRS = ("src", "extras", "presets", "installers")
PACKAGE_DOCS = (
    "INSTALL.md", "LICENSE", "THIRD_PARTY.md", "CHANGELOG.md",
    "docs/CONTROLS.md", "docs/USER_OPTS.md", "docs/TRANSLATIONS.md", "docs/PLUGIN_API.md",
)


def detect_version():
    main_lua = ROOT / "src/scripts/liquid_glass/main.lua"
    match = re.search(r'^\s*version\s*=\s*"(\d+\.\d+\.\d+)"', main_lua.read_text(encoding="utf-8"), re.M)
    if not match:
        raise ValueError(f"Missing release version in {main_lua}")
    return match.group(1)


def collect_entries():
    if (ROOT / ".git").exists():
        # A checkout can contain private files alongside published assets.
        listing = subprocess.check_output(
            ["git", "ls-files", "--cached", "-z", "--", *PACKAGE_DIRS], cwd=ROOT
        )
        files = [ROOT / name for name in listing.decode("utf-8").split("\0") if name]
    else:
        files = [path for name in PACKAGE_DIRS for path in (ROOT / name).rglob("*") if path.is_file()]
    files.extend(ROOT / name for name in PACKAGE_DOCS)
    entries = {path.relative_to(ROOT).as_posix(): path for path in files}
    entries["README.md"] = entries.pop("INSTALL.md")
    for required in ("src/scripts/liquid_glass/main.lua", "extras/equalizer/main.lua",
                     "presets/mpv.conf", "installers/install.ps1", "installers/uninstall.ps1"):
        if required not in entries:
            raise ValueError(f"Missing release input: {required}")
    return sorted(entries.items())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", help="Verify the version expected by a release job")
    parser.add_argument("--out-dir", type=Path, default=ROOT / "dist")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    version = detect_version()
    if args.version and args.version != version:
        parser.error(f"expected version {args.version}, found {version} in main.lua")
    entries = collect_entries()
    for name, path in entries:
        if not path.is_file():
            raise FileNotFoundError(name)
    archive_path = args.out_dir / f"mpv-liquid-glass-v{version}-install.zip"
    report = {"version": version, "archive": str(archive_path), "file_count": len(entries)}
    if args.dry_run:
        print(json.dumps(dict(report, dry_run=True, sample_entries=[name for name, _ in entries[:10]]), indent=2))
        return

    args.out_dir.mkdir(parents=True, exist_ok=True)
    # ZipInfo's fixed timestamp and mode make the package independent of checkout metadata.
    with tempfile.TemporaryDirectory(dir=args.out_dir) as stage:
        staged_zip = Path(stage) / archive_path.name
        with zipfile.ZipFile(staged_zip, "w") as archive:
            for name, path in entries:
                info = zipfile.ZipInfo(name)
                info.create_system = 3
                info.external_attr = 0o100644 << 16
                archive.writestr(info, path.read_bytes(), compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
        sha256 = hashlib.sha256(staged_zip.read_bytes()).hexdigest()
        sha_path = archive_path.with_suffix(".zip.sha256")
        staged_sha = Path(stage) / sha_path.name
        staged_sha.write_text(f"{sha256}  {archive_path.name}\n", encoding="ascii", newline="\n")
        staged_zip.replace(archive_path)
        staged_sha.replace(sha_path)
    print(json.dumps(dict(report, sha256_file=str(sha_path), sha256=sha256), indent=2))


if __name__ == "__main__":
    main()
