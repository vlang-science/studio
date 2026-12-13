# Vlang Science Studio Examples

Runnable end-to-end programs demonstrating `studio.core`, `studio.viz`, and `studio.server`
across all 6 Vlang Science domain packages (`vsl`, `vtl`, `vql`, `vdl`, `vsciml`, `vsim`).

1. **`reactive_science_notebook/`** — Builds a multi-cell reactive DAG spanning `vsl` (RK45 ODE +
   stats), `vtl` (tensor summary), `vdl` (DataFrame lazy query), `vsciml` (1D Poisson PINN), and
   `vsim` (simulation-only CartPole LQR), demonstrates transitive dirty invalidation, and renders
   WCAG 2.2 AA SVG outputs.
2. **`quantum_pqc_ai_studio/`** — Simulates a 1-qubit Bloch state and Steane `[[7,1,3]]` QEC
   syndrome via `vql`, visualizes a read-only `vpqc.migration`-compatible JSON report, and renders
   an AI agent/eval trace timeline as accessible SVGs.
3. **`static_portal_export/`** — Exercises `StudioHandler` CSRF/Origin/SandboxPolicy enforcement
   and exports a zero-execution static `.vnb.json` + HTML-fragment bundle for
   `vlang-science.github.io`.
4. **`desktop_studio/`** — Exercises `StudioDesktopApp` over `vulpi.runtime.MockBackend` (default
   headless smoke) or `vulpi.runtime.WebviewBackend` (`--gui` flag).

Run any example from `~/.vmodules/`:

```bash
v -no-parallel -cc gcc run ./studio/examples/reactive_science_notebook/main.v
```
