"""Isolated live Windows GPU UI verification harness for mpv-liquid-glass."""
import argparse
from datetime import datetime
from functools import partial
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import urllib.parse
import wave

import window_geometry

ROOT = Path(__file__).resolve().parents[1]
ARTIFACTS_DIR = ROOT / ".artifacts"

LUA_ERROR_PATTERNS = [
    re.compile(r"stack traceback:", re.I),
    re.compile(r"error in script", re.I),
    re.compile(r"attempt to (?:index|call|perform arithmetic|compare)", re.I),
    re.compile(r"assertion failed!", re.I),
    re.compile(r"\[(?:e|f)\]\[(?:vo/gpu(?:-next)?|libplacebo)(?:/|\])", re.I),
    re.compile(r"(?:failed to (?:compile|link) (?:shader|program)|shader compilation failed)", re.I),
]


def find_mpv(explicit_mpv=None):
    if explicit_mpv:
        p = Path(explicit_mpv)
        if p.is_file():
            return str(p)
        raise FileNotFoundError(f"mpv executable not found: {explicit_mpv}")
    for cand in (
        Path(r"C:\Program Files\MPV Player\mpv.exe"),
        Path(r"C:\Program Files (x86)\MPV Player\mpv.exe"),
    ):
        if cand.is_file():
            return str(cand)
    which = shutil.which("mpv")
    if which:
        return which
    raise FileNotFoundError("Could not locate mpv.exe; pass --mpv <path>")


def find_sample(explicit_sample=None):
    if explicit_sample:
        p = Path(explicit_sample)
        if p.is_file():
            return p
        raise FileNotFoundError(f"Sample media not found: {explicit_sample}")
    raise FileNotFoundError("Pass --sample <path-to-sample-video>")


def write_silent_wav(path: Path, duration_sec=0.25, rate=44100):
    frames = int(duration_sec * rate)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(rate)
        wf.writeframes(struct.pack("<" + "h" * frames, *([0] * frames)))


def stage_workspace(stage_root: Path, base_dir: Path, sample_path: Path):
    config_dir = stage_root / "config"
    media_dir = stage_root / "media"
    config_dir.mkdir(parents=True, exist_ok=True)
    media_dir.mkdir(parents=True, exist_ok=True)

    # Local extras fill gaps. The source being verified owns its bundled fonts.
    for opt_dir in ("fonts", "shaders"):
        src_opt = base_dir / opt_dir
        if src_opt.is_dir():
            shutil.copytree(src_opt, config_dir / opt_dir, dirs_exist_ok=True)

    # Core source tree
    src_dir = ROOT / "src"
    for item in src_dir.iterdir():
        dest = config_dir / item.name
        if item.is_dir():
            shutil.copytree(item, dest, dirs_exist_ok=True)
        else:
            shutil.copy2(item, dest)

    # Companion plugins under scripts/<name>/
    extras_dir = ROOT / "extras"
    extra_scripts = []
    for plugin_dir in sorted(p for p in extras_dir.iterdir() if p.is_dir()):
        dst = config_dir / "scripts" / plugin_dir.name
        shutil.copytree(plugin_dir, dst, dirs_exist_ok=True)
        extra_scripts.append(dst)

    # Presets with Windows D3D11 profile active
    presets_dir = ROOT / "presets"
    mpv_conf = (presets_dir / "mpv.conf").read_text(encoding="utf-8")
    mpv_conf = re.sub(
        r'^#\s*(include\s*=\s*"~~/profiles/windows-d3d11\.conf")',
        r"\1",
        mpv_conf,
        flags=re.M,
    )
    (config_dir / "mpv.conf").write_text(mpv_conf, encoding="utf-8")
    shutil.copy2(presets_dir / "input.conf", config_dir / "input.conf")
    profiles_dst = config_dir / "profiles"
    profiles_dst.mkdir(parents=True, exist_ok=True)
    shutil.copy2(
        presets_dir / "profiles" / "windows-d3d11.conf",
        profiles_dst / "windows-d3d11.conf",
    )

    # Staging-only observability hook
    hook_src = ROOT / "tests" / "support" / "test_hook.lua"
    shutil.copy2(hook_src, config_dir / "scripts" / "liquid_glass" / "api" / "test_hook.lua")

    # Deterministic media fixtures
    staged_sample = media_dir / "sample.mp4"
    shutil.copy2(sample_path, staged_sample)
    (media_dir / "test.srt").write_text(
        "1\n00:00:00,000 --> 00:00:02,000\nLiquid Glass Test Subtitle\n",
        encoding="utf-8",
    )
    write_silent_wav(media_dir / "test.wav")
    nested_dir = media_dir / "nested"
    nested_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(sample_path, nested_dir / "remove_me.mp4")
    (media_dir / "unrelated.glsl").write_text(
        "//!HOOK MAIN\nvec4 hook() { return HOOKED_tex(HOOKED_pos); }\n",
        encoding="utf-8",
    )

    recent = [
        {
            "title": "sample",
            "hint": "Fixture",
            "value": ["loadfile", str(staged_sample), "replace"],
        },
        {
            "title": "remove_me",
            "hint": "Nested",
            "value": ["loadfile", str(nested_dir / "remove_me.mp4"), "replace"],
        },
    ]
    (config_dir / "recent.json").write_text(
        json.dumps(recent, indent=2),
        encoding="utf-8",
    )

    return config_dir, media_dir, staged_sample, extra_scripts


class FixtureHTTPHandler(BaseHTTPRequestHandler):
    def __init__(self, *args, sample_bytes=b"", pid_box=None, out_dir=None, **kwargs):
        self.sample_bytes = sample_bytes
        self.pid_box = pid_box or {}
        self.out_dir = out_dir
        super().__init__(*args, **kwargs)

    def log_message(self, format, *args):
        return

    def do_HEAD(self):
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path in ("/sample.mp4", "/ok.mp4", "/slow.mp4"):
            self.send_response(200)
            self.send_header("Content-Type", "video/mp4")
            self.send_header("Content-Length", str(len(self.sample_bytes)))
            self.end_headers()
        else:
            self.send_response(404)
            self.end_headers()

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path in ("/sample.mp4", "/ok.mp4", "/slow.mp4"):
            if parsed.path == "/slow.mp4":
                time.sleep(1.25)
            self.send_response(200)
            self.send_header("Content-Type", "video/mp4")
            self.send_header("Content-Length", str(len(self.sample_bytes)))
            self.end_headers()
            try:
                self.wfile.write(self.sample_bytes)
            except OSError:
                pass
        elif parsed.path == "/inspect":
            qs = urllib.parse.parse_qs(parsed.query)
            cap = qs.get("capture", [None])[0]
            cap_path = str(self.out_dir / cap) if (cap and self.out_dir) else None
            pid = self.pid_box.get("pid")
            data = window_geometry.inspect(pid, cap_path) if pid else {"found": False}
            raw = json.dumps(data).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)
        else:
            self.send_response(404)
            self.send_header("Content-Type", "text/plain")
            self.send_header("Content-Length", "9")
            self.end_headers()
            self.wfile.write(b"Not Found")


def scan_runtime_errors(log_path: Path, verify_font_faces=False):
    if not log_path.is_file():
        return ["Missing mpv.log"]
    errors = []
    log = log_path.read_text(encoding="utf-8", errors="replace")
    for idx, line in enumerate(log.splitlines(), start=1):
        for pat in LUA_ERROR_PATTERNS:
            if pat.search(line):
                errors.append(f"L{idx}: {line.strip()}")
                break
    if verify_font_faces:
        for family, weight, face in (("Nunito", 400, "Regular"), ("Nunito Medium", 500, "Medium"),
                                     ("Nunito SemiBold", 700, "SemiBold")):
            selection = f"fontselect: ({family}, {weight}, 0) -> Nunito-{face},"
            if selection not in log:
                errors.append(f"Bundled Nunito {face} did not render at its intended weight")
    return errors


def main():
    parser = argparse.ArgumentParser(description="Run isolated live mpv GPU UI scenario tests.")
    parser.add_argument("--size", default="1280x720")
    parser.add_argument("--sample", required=True, help="Path to sample video fixture")
    parser.add_argument("--scenario", required=True, help="Path to Lua test scenario script")
    parser.add_argument("--base", type=Path, default=Path(os.environ.get("APPDATA", "")) / "mpv")
    parser.add_argument("--mpv", default=None)
    parser.add_argument("--timeout", type=int, default=60)
    args = parser.parse_args()

    mpv_bin = find_mpv(args.mpv)
    sample_src = find_sample(args.sample)
    scenario_path = Path(args.scenario)
    if not scenario_path.is_absolute():
        scenario_path = (ROOT / scenario_path).resolve()
    if not scenario_path.is_file():
        raise FileNotFoundError(f"Scenario script not found: {scenario_path}")

    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    out_dir = ARTIFACTS_DIR / f"{stamp}-{scenario_path.stem}-{args.size}"
    out_dir.mkdir(parents=True, exist_ok=True)
    report_path = out_dir / "report.json"
    log_path = out_dir / "mpv.log"

    sample_bytes = sample_src.read_bytes()
    pid_box = {}

    with tempfile.TemporaryDirectory(prefix="mpv_lg_test_") as tmp_dir:
        config_dir, media_dir, staged_sample, extra_scripts = stage_workspace(
            Path(tmp_dir), args.base, sample_src
        )

        handler = partial(
            FixtureHTTPHandler,
            sample_bytes=sample_bytes,
            pid_box=pid_box,
            out_dir=out_dir,
        )
        httpd = ThreadingHTTPServer(("127.0.0.1", 0), handler)
        port = httpd.server_address[1]

        import threading
        srv_thread = threading.Thread(target=httpd.serve_forever, daemon=True)
        srv_thread.start()

        try:
            lg_script_dir = config_dir / "scripts" / "liquid_glass"
            needed_extras = {"equalizer", "video_enhance", "native_dialogs", "smart_space"}
            script_flags = [f"--script={lg_script_dir}"]
            for es in extra_scripts:
                if es.name in needed_extras:
                    script_flags.append(f"--script={es}")
            script_flags.append(f"--script={scenario_path}")

            script_opts = ",".join([
                f"test_out={report_path.as_posix()}",
                f"test_art_dir={out_dir.as_posix()}",
                f"test_media_dir={media_dir.as_posix()}",
                f"test_sample={staged_sample.as_posix()}",
                f"test_http_base=http://127.0.0.1:{port}",
                f"test_size={args.size}",
            ])

            cmd = [
                mpv_bin,
                f"--config-dir={config_dir}",
                f"--watch-later-dir={config_dir / 'watch_later'}",
                "--load-scripts=no",
                *script_flags,
                f"--geometry={args.size}",
                f"--screenshot-directory={out_dir}",
                f"--log-file={log_path}",
                "--msg-level=all=v,liquid_glass=debug",
                f"--script-opts={script_opts}",
                "--idle=yes",
            ]

            proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            pid_box["pid"] = proc.pid
            try:
                proc.wait(timeout=args.timeout)
            except subprocess.TimeoutExpired:
                proc.terminate()
                proc.wait(timeout=5)
                raise RuntimeError(f"Scenario timed out after {args.timeout}s: {scenario_path.name}")
        finally:
            httpd.shutdown()
            httpd.server_close()

        runtime_errors = scan_runtime_errors(log_path, verify_font_faces=scenario_path == ROOT / "tests/speed_grid.lua")
        if not report_path.is_file():
            summary = {
                "status": "fail",
                "scenario": scenario_path.name,
                "error": "Scenario did not write report.json",
                "returncode": proc.returncode,
                "runtime_errors": runtime_errors,
                "artifacts_dir": str(out_dir),
            }
            print(json.dumps(summary, indent=2, ensure_ascii=False))
            return 1

        report = json.loads(report_path.read_text(encoding="utf-8-sig"))
        report["runtime_errors"] = runtime_errors
        report["returncode"] = proc.returncode
        report["artifacts_dir"] = str(out_dir)

        failures = list(report.get("failures") or [])
        ok = (report.get("status") == "ok") and not failures and not runtime_errors and proc.returncode == 0
        if not ok:
            report["status"] = "fail"
        print(json.dumps(report, indent=2, ensure_ascii=False))
        return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
