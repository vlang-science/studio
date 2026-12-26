# AGENTS.md — Maintainer & AI Agent Guide for `vlang-science/studio`

This file is the canonical operational contract for human maintainers and AI coding agents working
on `vlang-science/studio`. Read it together with [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md),
[`docs/SANDBOX_SECURITY.md`](docs/SANDBOX_SECURITY.md), [`ROADMAP.md`](ROADMAP.md), and
[`MAINTAINERS.md`](MAINTAINERS.md) before modifying code.

---

## 1. Purpose and Ecosystem Boundary

`studio` (`v.mod`: `name: 'studio'`, `version: '0.3.0'`, dependencies: `vsl`, `vtl`, `vql`,
`vdl`, `vpqc`, `langchainv`, `vsciml`, `vsim`, `science_mcp`, `vulpi`) is **Vlang Science Studio** -
a hard-sandboxed parallel reactive notebook DAG, visual node-flow pipeline workbench, pure-V
WCAG 2.2 AA visualizer, embedded `science-mcp` v0.2.0 server, and Vulpi v0.25.0 desktop app.

- `studio` MUST NEVER export cryptographic private keys or secret material. VPQC kernels perform
  only zero-secret FIPS 203/204/205 parameter checks/ephemeral self-tests and read-only NIST IR
  8547 migration audits, with `vlib/x/secret` redaction on sensitive parameters.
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
| `desktop/` | Vulpi `v0.25.0` desktop workbench (`StudioDesktopApp`, multi-window capability isolation `main`/`inspector`/`mcp-app`, SQLite Experiment Tracker, embedded `science-mcp` v0.2.0, `@vulpi-apps/*` `0.25.0` frontend, `cmd/main.v`) | Zero-port IPC (`vulpi://app`), deny-by-default `PermissionSet`, `MockBackend` headless tests |
| `examples/` | 4 runnable `main.v` programs + `examples/README.md` | Compiled & run by `bin/test` |
| `benchmarks/` | Single-core `-prod` DAG, `.vnb.json`, and SVG render throughput benchmarks | Warm-up outside timing |
| `docs/` | `ARCHITECTURE.md`, `SANDBOX_SECURITY.md`, `adr/ADR-001-studio-sandbox-and-reactive-dag.md` | Architecture & security contracts |
| `bin/`, `tools/`, `.github/` | Sequential `bin/test`, `audit_public_docs.vsh`, Danger.js, CI/Lint workflows | VSL/VTL standards parity |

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
v run studio/tools/audit_public_docs.vsh --root studio --summary
node --test studio/.github/danger/dangerfile.test.mjs
v run studio/benchmarks/run_benchmarks.vsh
```
