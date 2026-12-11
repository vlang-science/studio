# Studio Benchmark Results

Measured on **AMD Ryzen 9 5900X** (`x86_64`), pinned to a single core (`taskset -c 0`), compiled
with `v -no-parallel -prod -cc gcc -cflags -fno-lto`, warm-up iterations excluded from timing.

## Latest Recorded Results (`taskset -c 0`, `-prod`, 200 iterations)

| Workload | Latency (ms/op) | Throughput | Notes |
|---|---|---|---|
| `dag_topo_sort_64` | `0.0172 ms` | `58,055 ops/s` | 64-cell reactive DAG Kahn topological sort |
| `dag_invalidate_64` | `0.0324 ms` | `30,902 ops/s` | Transitive BFS dirty invalidation across 64 cells |
| `vnb_json_parse_64` | `0.3526 ms` | `2,836 ops/s` | Full `.vnb.json` decode + `SandboxPolicy` + cycle check |
| `svg_line_plot_64pts` | `0.0209 ms` | `47,950 ops/s` | Pure-V WCAG 2.2 AA SVG line plot (`64` points) |
| `python_json_loads_64` | `0.0211 ms` | `47,441 ops/s` | Python 3.14 `json.loads` baseline (unvalidated JSON) |

## Reproducing Locally

```bash
python3 studio/benchmarks/run_benchmarks.py
```

All V compiler runs execute from `~/.vmodules/` under `flock` + `systemd-run` (`2G` RAM,
`0` swap, `VJOBS=1`), and compiled binaries run pinned to core 0 (`taskset -c 0`).
