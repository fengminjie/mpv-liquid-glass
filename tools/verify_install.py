"""Exercise installer preview, hash verification, drift protection, and clean rollback against disposable fixtures."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def digest(path: Path):
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.exists() else None


def run_suite(shell: str, package_root: Path):
    passed = []
    # Each PowerShell edition discovers its own built-in modules on startup.
    env = {key: value for key, value in os.environ.items() if key.upper() != "PSMODULEPATH"}
    with tempfile.TemporaryDirectory(prefix="mpv-lg-install-test-") as temporary:
        work = Path(temporary).resolve()
        target = work / "mpv_target"
        state_dir = work / "state"
        target.mkdir()

        # Pre-existing unmanaged user file must survive install & uninstall untouched.
        sentinel = target / "user-private.txt"
        sentinel.write_text("preserve me", encoding="utf-8")

        # Simulate a prior managed file so we test overwriting & restoring a modified existing file.
        prior_conf = target / "script-opts" / "liquid_glass.conf"
        prior_conf.parent.mkdir(parents=True, exist_ok=True)
        prior_conf.write_text("# user prior config\nlanguage=en\n", encoding="utf-8")
        prior_conf_hash = digest(prior_conf)

        state_file = state_dir / "install-state.json"
        state_dir.mkdir(parents=True, exist_ok=True)
        state_file.write_text(json.dumps({
            "target": str(target),
            "files": [{"path": "script-opts/liquid_glass.conf", "afterSha256": prior_conf_hash}],
        }), encoding="utf-8")
        initial_state = state_file.read_bytes()

        install_cmd = [
            shell, "-NoProfile", "-File", str(package_root / "installers" / "install.ps1"),
            "-Target", str(target),
            "-StateDir", str(state_dir),
            "-Extras", "equalizer,video_enhance",
        ]

        def run(args, expect_ok=True):
            res = subprocess.run(args, env=env, capture_output=True, timeout=30)
            ok = (res.returncode == 0)
            if ok != expect_ok:
                out = (res.stdout + res.stderr).decode("utf-8", errors="replace")
                raise AssertionError(f"Unexpected exit {res.returncode} for {args}: {out}")
            return res

        # 1. Preview does not modify target or state
        run(install_cmd)
        assert state_file.read_bytes() == initial_state
        assert not (target / "scripts" / "liquid_glass" / "main.lua").exists()
        passed.append("preview does not modify target or state")

        # 2. Apply installs src + selected extras and matches SHA256
        run(install_cmd + ["-Apply"])
        state = json.loads(state_file.read_text(encoding="utf-8-sig"))
        for src_file in (package_root / "src").rglob("*"):
            if src_file.is_file():
                rel = src_file.relative_to(package_root / "src")
                assert digest(src_file) == digest(target / rel), f"Mismatch for {rel}"
        assert (target / "scripts" / "equalizer" / "main.lua").exists()
        assert (target / "scripts" / "video_enhance" / "main.lua").exists()
        assert not (target / "scripts" / "live_streams" / "main.lua").exists()
        passed.append("install hashes match source and honor -Extras filter")

        # 3. Repeat install is idempotent
        run(install_cmd + ["-Apply"])
        passed.append("repeat install is idempotent")

        # 4. Install refuses to overwrite post-install user edits
        main_lua = target / "scripts" / "liquid_glass" / "main.lua"
        main_lua.write_text(main_lua.read_text(encoding="utf-8") + "\n-- user edit\n", encoding="utf-8")
        run(install_cmd + ["-Apply"], expect_ok=False)
        passed.append("install refuses to overwrite later user edits")

        # 5. Uninstall refuses to overwrite post-install user edits
        uninstall_cmd = [
            shell, "-NoProfile", "-File", str(package_root / "installers" / "uninstall.ps1"),
            "-Backup", state["backup"],
            "-StateDir", str(state_dir),
        ]
        run(uninstall_cmd, expect_ok=False)
        passed.append("uninstall refuses to overwrite later user edits")

        # 6. Restore original managed hash, then clean uninstall restores prior config & removes added files
        shutil.copy2(package_root / "src" / "scripts" / "liquid_glass" / "main.lua", main_lua)
        run(uninstall_cmd)
        assert digest(prior_conf) == prior_conf_hash
        assert not main_lua.exists()
        assert sentinel.read_text(encoding="utf-8") == "preserve me"
        passed.append("rollback restores prior files, removes added files, and preserves unmanaged files")

        # Follow the README for a first installation from an extracted release.
        fresh_target = work / "fresh portable config"
        fresh_state = work / "fresh state"
        fresh_cmd = [
            shell, "-NoProfile", "-File", str(package_root / "installers" / "install.ps1"),
            "-Target", str(fresh_target), "-StateDir", str(fresh_state), "-IncludePresets",
        ]
        preview = run(fresh_cmd)
        assert b"mpv.conf" in preview.stdout and not fresh_target.exists() and not fresh_state.exists()
        passed.append("first-run preview lists presets without creating directories")

        run(fresh_cmd + ["-Apply"])
        fresh_record = json.loads((fresh_state / "install-state.json").read_text(encoding="utf-8-sig"))
        for item in fresh_record["files"]:
            assert digest(fresh_target / item["path"]) == item["afterSha256"].lower()
        for preset in ("mpv.conf", "input.conf", "profiles/windows-d3d11.conf"):
            assert digest(fresh_target / preset) == digest(package_root / "presets" / preset)
        for plugin in (package_root / "extras").iterdir():
            if plugin.is_dir():
                assert (fresh_target / "scripts" / plugin.name / "main.lua").is_file()
        passed.append("fresh install includes all plugins and presets and verifies their hashes")

        custom_conf = fresh_target / "mpv.conf"
        custom_conf.write_bytes(b"# keep my edits\n")
        run(fresh_cmd + ["-Apply"], expect_ok=False)
        run(fresh_cmd + ["-Force", "-Apply"])
        assert digest(custom_conf) == digest(package_root / "presets" / "mpv.conf")
        run([shell, "-NoProfile", "-File", str(package_root / "installers" / "uninstall.ps1"),
             "-StateDir", str(fresh_state)])
        assert custom_conf.read_bytes() == b"# keep my edits\n"
        passed.append("forced reinstall backs up user edits and default rollback restores them")
    return passed


def main():
    parser = argparse.ArgumentParser(description="Verify PowerShell installer safety and rollback.")
    parser.add_argument("--shell", default=None, help="Explicit PowerShell executable to test")
    parser.add_argument("--package-root", type=Path, default=ROOT,
                        help="Root of the checkout or extracted installer ZIP")
    args = parser.parse_args()

    if args.shell:
        shells = [args.shell]
    else:
        shells = []
        seen = set()
        for name in ("powershell", "pwsh"):
            found = shutil.which(name)
            if found and found.lower() not in seen:
                seen.add(found.lower())
                shells.append(found)
        if not shells:
            raise RuntimeError("PowerShell executable not found on PATH")

    results = {}
    for sh in shells:
        results[Path(sh).name] = run_suite(sh, args.package_root.resolve())

    print(json.dumps({"shells": list(results.keys()), "results": results}, indent=2))


if __name__ == "__main__":
    main()
