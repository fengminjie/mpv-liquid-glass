"""Interactive window resize performance benchmark harness for mpv-liquid-glass."""
import argparse
from datetime import datetime
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

import verify_ui
import window_geometry

ROOT = Path(__file__).resolve().parents[1]
ARTIFACTS_DIR = ROOT / ".artifacts"


def resize_window(pid, width, height):
    import ctypes
    from ctypes import wintypes

    user32 = ctypes.WinDLL("user32", use_last_error=True)
    geom = window_geometry.inspect(pid)
    if not geom.get("found"):
        return False
    hwnd = geom["hwnd"]
    x1, y1, _, _ = geom["window_rect"]
    return bool(user32.MoveWindow(wintypes.HWND(hwnd), x1, y1, int(width), int(height), True))


def main():
    parser = argparse.ArgumentParser(description="Benchmark window resize smoothness with liquid_glass.")
    parser.add_argument("--sample", required=True)
    parser.add_argument("--base", type=Path, default=Path(os.environ.get("APPDATA", "")) / "mpv")
    parser.add_argument("--mpv", default=None)
    parser.add_argument("--steps", type=int, default=12)
    args = parser.parse_args()

    mpv_bin = verify_ui.find_mpv(args.mpv)
    sample_src = verify_ui.find_sample(args.sample)
    probe_lua = ROOT / "tests" / "resize_probe.lua"

    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    out_dir = ARTIFACTS_DIR / f"{stamp}-benchmark-resize"
    out_dir.mkdir(parents=True, exist_ok=True)
    probe_out = out_dir / "probe.json"

    with tempfile.TemporaryDirectory(prefix="mpv_lg_resize_") as tmp_dir:
        config_dir, _, staged_sample, _ = verify_ui.stage_workspace(
            Path(tmp_dir), args.base, sample_src
        )
        cmd = [
            mpv_bin,
            f"--config-dir={config_dir}",
            "--load-scripts=no",
            f"--script={config_dir / 'scripts' / 'liquid_glass'}",
            f"--script={probe_lua}",
            "--geometry=960x540",
            "--pause",
            f"--log-file={out_dir / 'mpv.log'}",
            f"--script-opts=probe_out={probe_out.as_posix()}",
            str(staged_sample),
        ]

        proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            deadline = time.monotonic() + 10.0
            while time.monotonic() < deadline:
                if window_geometry.inspect(proc.pid).get("found"):
                    break
                time.sleep(0.1)
            time.sleep(0.8)

            latencies_ms = []
            for i in range(args.steps):
                w = 960 + (i % 6) * 80
                h = 540 + (i % 6) * 45
                t0 = time.perf_counter()
                resize_window(proc.pid, w, h)
                latencies_ms.append(round((time.perf_counter() - t0) * 1000.0, 2))
                time.sleep(0.05)

            time.sleep(0.6)
            proc.terminate()
            proc.wait(timeout=5)
        finally:
            if proc.poll() is None:
                proc.kill()

        report = {
            "status": "ok",
            "steps": args.steps,
            "movewindow_ms": latencies_ms,
            "avg_movewindow_ms": round(sum(latencies_ms) / max(1, len(latencies_ms)), 2),
        }
        if probe_out.is_file():
            report["probe"] = json.loads(probe_out.read_text(encoding="utf-8-sig"))
        print(json.dumps(report, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
