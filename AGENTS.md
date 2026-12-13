# AGENTS.md — Maintainer & AI Agent Guide for `vlang-science/studio`

This file is the canonical operational contract for human maintainers and AI coding agents working
on `vlang-science/studio`. Read it together with [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md),
[`docs/SANDBOX_SECURITY.md`](docs/SANDBOX_SECURITY.md), [`ROADMAP.md`](ROADMAP.md), and
[`MAINTAINERS.md`](MAINTAINERS.md) before modifying code.

---

## 1. Purpose and Ecosystem Boundary

`studio` (`v.mod`: `name: 'studio'`, `version: '0.1.0'`, dependencies: `vsl`, `vtl`, `vql`,
`vdl`, `vsciml`, `vsim`) is **Vlang Science Studio** — a sandboxed reactive notebook DAG,
WCAG 2.2 AA pure-V scientific visualizer, and localhost studio server / static portal exporter.

- `studio` MUST NEVER import `vpqc` or handle cryptographic secret material. PQC risk summaries
  consume read-only JSON reports matching the `vpqc.migration` schema.
- `studio` MUST NEVER execute arbitrary `v run`, `os.system`, shell commands, or unconstrained
  network fetches inside notebook cells. All execution routes through `core.SandboxPolicy` and
  registered deterministic typed kernels.
- Downstream dependencies (`vsl`, `vtl`, `vql`, `vdl`, `vsciml`, `vsim`) MUST NEVER import
  `studio`.

---

## 2. Repository and Module Map

| Path | Responsibility | Notes |
|---|---|---|
| `viz/` | Pure-V WCAG 2.2 AA SVG & JSON visualizers (`plot`, `quantum_tensor`, `pqc_report`, `ai_trace`, `accessibility`) | Light/dark CSS vars, `role="img"`, `<title>`, `<desc>` |
| `core/` | Reactive notebook DAG (`Notebook`, `Cell`, topological sort, cycle rejection, dirty invalidation, `.vnb.json`) & `SandboxPolicy` typed kernels | Dispatches to `vsl`, `vtl`, `vql`, `vdl`, `vsciml`, `vsim` |
| `server/` | Loopback-only (`127.0.0.1`) `StudioHandler` with Origin/CSRF checks + static `.vnb.json` / HTML-fragment bundle exporter | Zero unrestricted execution on public websites |
| `desktop/` | Vulpi `v0.14.0` desktop workbench (`StudioDesktopApp`, capability-gated `vulpi.ipc.Router`, `vulpi://app/` embedded `dist/`, `cmd/main.v`, `frontend/`) | Zero-port IPC (`vulpi://app`), deny-by-default `PermissionSet`, `MockBackend` headless tests |
| `examples/` | 4 runnable `main.v` programs + `examples/README.md` | Compiled & run by `bin/test` |
| `benchmarks/` | Single-core `-prod` DAG, `.vnb.json`, and SVG render throughput benchmarks | Warm-up outside timing |
| `docs/` | `ARCHITECTURE.md`, `SANDBOX_SECURITY.md`, `adr/ADR-001-studio-sandbox-and-reactive-dag.md` | Architecture & security contracts |
| `bin/`, `tools/`, `.github/` | Sequential `bin/test`, `audit_public_docs.py`, Danger.js, CI/Lint workflows | VSL/VTL standards parity |

Do **not** introduce new top-level directories or `*/v.mod` submodules without updating this map,
`docs/ARCHITECTURE.md`, and `knownTopLevelDirs` in `.github/danger/danger-core.mjs`.

---

## 3. Hard Sandbox & Accessibility Contracts

- `SandboxPolicy` invariants (`allow_shell=false`, `allow_network=false`,
  `allow_arbitrary_codegen=false`, `max_cells <= 256`, `max_output_bytes <= 16 MiB`,
  `timeout_ms <= 60_000`) MUST be enforced on creation, `.vnb.json` load, and HTTP request run.
- Every SVG generated in `viz/` MUST include `role="img"`, `<title>`, `<desc>`, HTML-escaped text,
  and >= 4.5:1 text / >= 3:1 graphical contrast in both light and dark themes.

---

## 4. Verification Commands (Workstation Safe)

Check `pgrep -a -x v || true` before invoking V, and run from `~/.vmodules/` under `flock` and
`systemd-run` (`MemoryMax=2G`, `MemorySwapMax=0`, `CPUQuota=150%`, `VJOBS=1`):

```bash
./studio/bin/test
./studio/bin/test --prod
python3 studio/tools/audit_public_docs.py --root studio --summary
node --test studio/.github/danger/dangerfile.test.mjs
python3 studio/benchmarks/run_benchmarks.py
```
