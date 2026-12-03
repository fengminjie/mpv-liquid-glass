"""Animation frame cadence benchmark harness for mpv-liquid-glass."""
import argparse
from datetime import datetime
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

import verify_ui

ROOT = Path(__file__).resolve().parents[1]
ARTIFACTS_DIR = ROOT / ".artifacts"


def main():
    parser = argparse.ArgumentParser(description="Benchmark liquid_glass tick/animation cadence.")
    parser.add_argument("--sample", required=True)
    parser.add_argument("--base", type=Path, default=Path(os.environ.get("APPDATA", "")) / "mpv")
    parser.add_argument("--mpv", default=None)
    parser.add_argument("--timeout", type=int, default=30)
    args = parser.parse_args()

    mpv_bin = verify_ui.find_mpv(args.mpv)
    sample_src = verify_ui.find_sample(args.sample)
    probe_lua = ROOT / "tests" / "animation_probe.lua"

    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    out_dir = ARTIFACTS_DIR / f"{stamp}-benchmark-anim"
    out_dir.mkdir(parents=True, exist_ok=True)
    probe_out = out_dir / "probe.json"

    with tempfile.TemporaryDirectory(prefix="mpv_lg_anim_") as tmp_dir:
        config_dir, _, staged_sample, _ = verify_ui.stage_workspace(
            Path(tmp_dir), args.base, sample_src
        )
        cmd = [
            mpv_bin,
            f"--config-dir={config_dir}",
            "--load-scripts=no",
            f"--script={config_dir / 'scripts' / 'liquid_glass'}",
            f"--script={probe_lua}",
            "--geometry=1280x720",
            "--pause",
            f"--log-file={out_dir / 'mpv.log'}",
            f"--script-opts=probe_out={probe_out.as_posix()}",
            str(staged_sample),
        ]

        t0 = time.perf_counter()
        proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        proc.wait(timeout=args.timeout)
        elapsed = round(time.perf_counter() - t0, 3)

    report = {
        "status": "ok" if probe_out.is_file() else "fail",
        "elapsed_sec": elapsed,
        "probe": json.loads(probe_out.read_text(encoding="utf-8-sig")) if probe_out.is_file() else None,
    }
    print(json.dumps(report, indent=2))
    return 0 if report["status"] == "ok" else 1


if __name__ == "__main__":
    raise SystemExit(main())
