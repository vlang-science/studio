# ADR-001: Studio Hard Sandbox, Reactive Notebook DAG, and WCAG 2.2 AA Visualizers

**Status:** Accepted  
**Date:** 2026-12-11

## Context

`vlang-science/studio` integrates six domain libraries (`vsl`, `vtl`, `vql`, `vdl`,
`vsciml`, `vsim`) into a reactive notebook, visualization, and localhost serving experience,
while also generating static bundles for `vlang-science.github.io`. Exposing arbitrary `v run`
compilation or shell execution over HTTP or public web pages would create unacceptable
remote code execution and supply-chain risks.

## Decisions

### 1. Typed Kernel Allowlist Under Hard `SandboxPolicy` (`core/`)
- `SandboxPolicy` strictly prohibits `allow_shell=true`, `allow_network=true`, and
  `allow_arbitrary_codegen=true`, and caps `max_cells`, `max_output_bytes`, and `timeout_ms`.
- Cells execute exclusively through registered deterministic typed kernels (`vsl.stats_summary`,
  `vsl.ode_harmonic`, `vtl.tensor_summary`, `vql.bloch_circuit`, `vql.qec_steane`,
  `vdl.frame_query`, `vsciml.pinn_poisson`, `vsim.cartpole_lqr`, `viz.*`, `markdown.render`).
- Reactive dependencies form a validated DAG (Kahn's topological sort, cycle rejection, transitive
  dirty invalidation) persisted via deterministic `.vnb.json` with SHA-256 output digests.

### 2. Pure-V WCAG 2.2 AA SVG Visualizers & Read-Only PQC Schema (`viz/`)
- All charts, Bloch projections, Steane QEC syndromes, PQC risk reports, and AI trace timelines are
  rendered in pure V with `role="img"`, `<title>`, `<desc>`, `encoding.html` escaping, and CSS
  custom-property light/dark palettes verified mathematically against WCAG 2.2 AA contrast ratios.
- PQC visualization consumes read-only JSON matching `vpqc.migration.InventoryReport` without
  adding `vpqc` to `v.mod` or touching secret key material.

### 3. Loopback HTTP Server & Zero-Execution Static Bundle Exporter (`server/`)
- `StudioHandler` binds to `127.0.0.1` by default, rejects non-loopback `Host` headers and
  cross-origin `POST` requests, and allows synchronous unit testing via `handler.handle(req)`.
- `export_static_bundle` generates self-contained precomputed HTML + `.vnb.json` fragments with
  zero executable scripts for safe hosting on `vlang-science.github.io`.

## Consequences

- Studio achieves reactive multi-domain execution and publication-grade accessible visualization
  without ever exposing arbitrary native code execution.
- Adding a new domain capability requires adding a typed kernel descriptor, bounded parameter
  parser, and unit/security tests rather than opening a shell escape.
