<div align="center">
  <p>
    <img
        width="188"
        height="188"
        src="assets/studio-logo.svg"
        alt="Vlang Science Studio logo"
    >
  </p>
  <h1>Vlang Science Studio</h1>

[Vlang Science](https://github.com/vlang-science) |
[vlang.io](https://vlang.io) |
[Portal](https://vlang-science.github.io/studio/) |
[Architecture](./docs/ARCHITECTURE.md) |
[Sandbox Security](./docs/SANDBOX_SECURITY.md) |
[Roadmap](./ROADMAP.md) |
[Examples](./examples/) |
[Benchmarks](./benchmarks/RESULTS.md) |
[Contributing](CONTRIBUTING.md)

[![Studio CI][cibadge]][ciurl]
[![V Lint][lintbadge]][linturl]
[![Danger PR Policy][dangerbadge]][dangerurl]
[![MegaLinter][mlbadge]][mlurl]
[![License: MIT][licensebadge]][licenseurl]

</div>

Hard-sandboxed reactive notebook DAG, pure-V **WCAG 2.2 AA** scientific/quantum/PQC/AI
visualizers, native **Vulpi `v0.14.0`** desktop workbench, loopback-only (`127.0.0.1`) HTTP studio
server, and zero-execution static bundle exporter across the Vlang Science ecosystem for V
`0.5.3+`.

## Hard Sandbox & Security Guarantee

- **Zero Arbitrary Code Execution:** `core.SandboxPolicy` enforces `allow_shell=false`,
  `allow_network=false`, `allow_arbitrary_codegen=false`, `max_cells=64`,
  `max_output_bytes=1_048_576`, and `timeout_ms=5000`. Cells execute **only** registered
  deterministic typed kernels (`vsl`, `vtl`, `vql`, `vdl`, `vsciml`, `vsim`, `viz`).
- **Zero Direct `vpqc` Secrets:** `studio` never imports `vpqc` or handles private key material.
  `viz/pqc_report.v` consumes read-only JSON matching the `vpqc.migration.InventoryReport` schema.
- **Safe Public Web Embeds:** `server.StudioHandler` binds exclusively to loopback `127.0.0.1`
  with `Host` and `Origin` CSRF validation; `server.export_static_bundle` emits precomputed HTML
  + `.vnb.json` fragments with zero executable `<script>` blocks for `vlang-science.github.io`.

## Installation

```bash
v install https://github.com/vlang-science/studio
```

If dependencies are not yet installed under `$HOME/.vmodules/`, install the Vlang Science stack and
Vulpi:

```bash
v install https://github.com/vlang-science/vsl
v install https://github.com/vlang-science/vtl
v install https://github.com/vlang-science/vql
v install https://github.com/vlang-science/vdl
v install https://github.com/vlang-science/vsciml
v install https://github.com/vlang-science/vsim
v install https://github.com/vulpi-apps/vulpi
```

## Architecture

```mermaid
flowchart LR
  subgraph Ecosystem["Domain Libraries (Zero Circular Deps)"]
    VSL["vsl (stats, ODE, LA)"]
    VTL["vtl (Tensor, autograd)"]
    VQL["vql (Bloch, Steane QEC)"]
    VDL["vdl (DataFrame, lazy)"]
    VSCIML["vsciml (PINN, SINDy)"]
    VSIM["vsim (CartPole LQR)"]
    VPQC["vpqc.migration JSON (Read-Only)"]
  end

  subgraph Studio["vlang-science/studio"]
    CORE["core/ (Reactive DAG + SandboxPolicy)"]
    VIZ["viz/ (WCAG 2.2 AA SVG + JSON)"]
    SRV["server/ (127.0.0.1 CSRF Server + Static Exporter)"]
    DSK["desktop/ (Vulpi v0.14.0 IPC + Webview Workbench)"]
  end

  VSL --> CORE
  VTL --> CORE
  VQL --> CORE
  VDL --> CORE
  VSCIML --> CORE
  VSIM --> CORE
  VPQC -.-> VIZ
  VIZ --> CORE
  CORE --> SRV
  VIZ --> SRV
  CORE --> DSK
  VIZ --> DSK
  SRV --> DSK
```

| Package | Highlights |
|---|---|
| `studio.core` | Reactive `Notebook` DAG, Kahn topological sort, cycle rejection, transitive dirty invalidation, deterministic `.vnb.json`, SHA-256 output digests, and `SandboxPolicy` typed kernels. |
| `studio.viz` | Pure-V **WCAG 2.2 AA** SVG + JSON visualizers (`role="img"`, `<title>`, `<desc>`, light/dark CSS variables, verified >= 4.5:1 text / >= 3:1 graphics contrast) for line/scatter/heatmap plots, `vtl` tensors, `vql` Bloch/QEC syndromes, read-only PQC risk reports, and AI eval traces. |
| `studio.server` | Loopback-only (`127.0.0.1`) `StudioHandler` with `Origin`/CSRF guards + static `.vnb.json` & HTML-fragment exporter for `vlang-science.github.io`. |
| `studio.desktop` | Native Vulpi `v0.14.0` desktop shell (`vulpi://app/` embedded frontend, zero-port `vulpi.ipc.Router`, deny-by-default `PermissionSet`, `vulpi.plugins.storage` workspace persistence, and headless `MockBackend` tests). |

## Quick Start

```v
module main

import studio.core
import studio.server

fn main() {
	mut nb := core.new_notebook(id: 'demo', title: 'Reactive Studio') or { panic(err) }
	nb.add_cell(core.Cell{
		id:     'stats'
		title:  'Descriptive Stats'
		kind:   .vsl_stats
		kernel: 'vsl.stats_summary'
		params: {
			'values': '2.0,4.0,6.0,8.0'
		}
	}) or { panic(err) }
	nb.add_cell(core.Cell{
		id:     'qec'
		title:  'Steane QEC Syndrome'
		kind:   .vql_qec
		kernel: 'vql.qec_steane'
		params: {
			'qubit': '3'
			'pauli': 'y'
		}
	}) or { panic(err) }

	summary := core.run_notebook(mut nb, true) or { panic(err) }
	println('Executed ${summary.executed_cells.len} cells')
	bundle := server.export_static_bundle(nb) or { panic(err) }
	println('Static bundle sha256=${bundle.bundle_sha256}')
}
```

## Examples & Benchmarks

- Examples: `examples/reactive_science_notebook`, `examples/quantum_pqc_ai_studio`,
  `examples/static_portal_export`, `examples/desktop_studio`
- Desktop GUI launch (requires GTK3 / WebKitGTK 4.1 on Linux):
  `v -no-parallel -cc gcc run ./studio/desktop/cmd/main.v`
- Benchmarks (`-prod`, `taskset -c 0`): [`benchmarks/RESULTS.md`](benchmarks/RESULTS.md)
  (`python3 benchmarks/run_benchmarks.py`)
- PNG logo asset: [`assets/studio-logo.png`](assets/studio-logo.png)

## Verification

```bash
./bin/test
./bin/test --prod
python3 tools/audit_public_docs.py --summary
node --test .github/danger/dangerfile.test.mjs
```

## License

MIT — see [`LICENSE`](LICENSE).

[cibadge]: https://github.com/vlang-science/studio/actions/workflows/ci.yml/badge.svg
[ciurl]: https://github.com/vlang-science/studio/actions/workflows/ci.yml
[lintbadge]: https://github.com/vlang-science/studio/actions/workflows/v-lint.yml/badge.svg
[linturl]: https://github.com/vlang-science/studio/actions/workflows/v-lint.yml
[dangerbadge]: https://github.com/vlang-science/studio/actions/workflows/danger.yml/badge.svg
[dangerurl]: https://github.com/vlang-science/studio/actions/workflows/danger.yml
[mlbadge]: https://github.com/vlang-science/studio/actions/workflows/mega-linter.yml/badge.svg
[mlurl]: https://github.com/vlang-science/studio/actions/workflows/mega-linter.yml
[licensebadge]: https://img.shields.io/badge/License-MIT-blue.svg
[licenseurl]: LICENSE
