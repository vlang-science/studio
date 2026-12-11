#!/usr/bin/env python3
"""Run Vlang Science Studio single-core -prod benchmarks and Python JSON baseline."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path


def main() -> int:
    studio_root = Path(__file__).resolve().parent.parent
    vmodules_root = studio_root.parent
    bench_v = studio_root / "benchmarks" / "studio_bench.v"

    with tempfile.TemporaryDirectory(prefix="studio_bench_") as tmpdir:
        bin_path = Path(tmpdir) / "studio_bench.bin"
        compile_cmd = [
            "v", "-no-parallel", "-prod", "-cc", "gcc",
            "-cflags", "-fno-lto", "-o", str(bin_path), str(bench_v),
        ]
        if shutil.which("flock") and shutil.which("systemd-run") and not os.environ.get("CI"):
            compile_cmd = [
                "flock", "/tmp/vlang_science_v.lock",
                "systemd-run", "--user", "--scope", "--quiet",
                "-p", "MemoryMax=2G", "-p", "MemorySwapMax=0", "-p", "CPUQuota=150%",
                "/usr/bin/env", "VJOBS=1", f"VMODULES={vmodules_root}",
                *compile_cmd,
            ]
        subprocess.run(compile_cmd, cwd=vmodules_root, check=True)

        run_cmd = [str(bin_path)]
        if os.environ.get("CI"):
            run_cmd.append("--smoke")
        if shutil.which("taskset"):
            run_cmd = ["taskset", "-c", "0", *run_cmd]
        subprocess.run(run_cmd, check=True)

    # Python 3.14 stdlib json.loads baseline for 64-cell .vnb.json comparison
    sample = json.dumps({
        "id": "bench-64",
        "schema_version": "vnb/1.0",
        "cells": [{"id": f"c_{i}", "kernel": "markdown.render", "depends_on": [f"c_{i-1}"] if i else []} for i in range(64)],
    })
    for _ in range(5):
        json.loads(sample)
    t0 = time.perf_counter()
    for _ in range(200):
        json.loads(sample)
    elapsed_ms = (time.perf_counter() - t0) * 1000.0
    print(f"python_json_loads_64:  {elapsed_ms / 200.0:.4f} ms/op ({200.0 / (elapsed_ms / 1000.0):.0f} ops/s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
