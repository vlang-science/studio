# Changelog

All notable changes to `vlang-science/studio` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-11

### Added
- `core/`: Reactive notebook DAG (`Notebook`, `Cell`, topological sort, cycle rejection, transitive
  dirty invalidation, deterministic `.vnb.json` serialization/deserialization) and hard
  `SandboxPolicy` (`allow_shell: false`, `allow_network: false`, `allow_arbitrary_codegen: false`,
  `max_cells: 64`, `max_output_bytes: 1_048_576`, `timeout_ms: 5000`) executing only registered
  deterministic typed kernels across `vsl`, `vtl`, `vql`, `vdl`, `vsciml`, and `vsim`.
- `viz/`: Pure-V WCAG 2.2 AA compliant SVG and JSON visualizers (`role="img"`, `<title>`, `<desc>`,
  light/dark CSS variables, verified contrast ratios) for line/scatter/heatmap plots, `vtl` tensor
  summaries, `vql` Bloch-sphere & Steane QEC syndrome views, read-only `vpqc.migration` PQC risk
  reports (zero `vpqc` dependency), and AI agent/eval trace timelines.
- `server/`: Loopback-only (`127.0.0.1`) `StudioHandler` with `Origin`/CSRF checks, security headers,
  and strict `SandboxPolicy` enforcement, plus zero-execution static `.vnb.json` + HTML-fragment
  bundle exporter for `vlang-science.github.io`.
- Tooling & governance: `bin/test`, `tools/audit_public_docs.py`, `Makefile`, `dangerfile.js`,
  `.github/workflows/{ci,v-lint,danger,mega-linter}.yml`, `docs/ARCHITECTURE.md`,
  `docs/SANDBOX_SECURITY.md`, `docs/adr/ADR-001-studio-sandbox-and-reactive-dag.md`, 3 runnable
  examples, and `-prod` single-core benchmarks.
