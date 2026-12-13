# Vlang Science Studio Roadmap

## `v0.1.0` (Current Vertical Slice)
- [x] `core/`: Reactive notebook DAG (`Notebook`, `Cell`, topological sort, cycle rejection,
      transitive dirty invalidation, deterministic `.vnb.json`) and hard `SandboxPolicy`
- [x] `core/` kernels: Typed deterministic execution across `vsl` (stats/ODE), `vtl` (tensor
      summary), `vql` (Bloch sphere & Steane QEC), `vdl` (lazy DataFrame query), `vsciml` (1D
      Poisson PINN), and `vsim` (simulation-only CartPole LQR)
- [x] `viz/`: Pure-V WCAG 2.2 AA SVG + JSON visualizers (line/scatter/heatmap plots, `vtl` tensor
      summary, `vql` Bloch/QEC syndrome, read-only `vpqc.migration` PQC risk report, AI trace
      timeline)
- [x] `server/`: Loopback-only (`127.0.0.1`) HTTP handler with Origin/CSRF validation + static
      `.vnb.json`/HTML-fragment exporter for `vlang-science.github.io`
- [x] `desktop/`: Native Vulpi `v0.14.0` desktop workbench (`StudioDesktopApp`, capability-gated
      `vulpi.ipc.Router`, embedded `vulpi://app/` frontend, and `vulpi.plugins.storage`)

## `v0.2.0` (Planned)
- [ ] Streaming WebSocket/SSE reactive cell progress updates on loopback `127.0.0.1`
- [ ] Multi-cell comparison overlays (PINN vs RK45 residuals, QEC threshold curves)
- [ ] Optional isolated ephemeral worker-process jail behind explicit build flag for user-local CLI
- [ ] Interactive static `.vnb.json` viewer component on `vlang-science.github.io/studio/`
