# Studio Benchmarks

Reproducible single-core (`taskset -c 0`) `-prod` benchmarks measuring:

- 64-cell reactive notebook DAG topological sort (`core.topological_order`)
- 64-cell transitive dirty invalidation (`core.invalidate_downstream`)
- Deterministic `.vnb.json` validation & deserialization (`core.notebook_from_vnb_json`) vs
  Python `json.loads`
- Pure-V WCAG 2.2 AA SVG plotting throughput (`viz.render_line_plot_svg`)

See [`RESULTS.md`](RESULTS.md) for measured host numbers and run locally via:

```bash
python3 studio/benchmarks/run_benchmarks.py
```
