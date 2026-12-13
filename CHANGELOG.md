# Changelog

All notable changes to `vlang-science/studio` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-12-13

### Added
- `desktop/`: Native **Vulpi `v0.14.0`** desktop workbench (`StudioDesktopApp`, capability-gated
  `vulpi.ipc.Router`, embedded `vulpi://app/` Vite+TypeScript frontend with strict CSP,
  `vulpi.plugins.storage` workspace persistence, `desktop/cmd/main.v` GUI entrypoint, and headless
  `MockBackend` unit tests in `desktop/desktop_test.v`).
- `examples/desktop_studio/`: Runnable desktop example supporting headless `MockBackend` smoke and
  `--gui` `WebviewBackend` mode.
- `vulpi.config.json` & root `v.mod`: Configured `io.vlangscience.studio` manifest with Vulpi JSON
  `$schema` (`https://vulpi-apps.github.io/schemas/v1/vulpi.config.schema.json`) and pinned
  `vulpi-apps/vulpi@v0.14.0`.
- `.github/workflows/release.yml`: Cross-platform desktop release pipeline publishing Linux
  (`.AppImage`, `.deb`, `.tar.gz`), macOS (`.dmg`), and Windows (NSIS `.exe` installer and
  portable `.zip` with `WebView2Loader.dll`) artifacts, `SHA256SUMS`, CycloneDX SBOM, and GitHub
  build provenance attestations.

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
- `server/`: Loopback-only (`127.0.0.1`) `StudioHandler` with `Origin`/CSRF checks,
  security headers, and strict `SandboxPolicy` enforcement, plus zero-execution static
  `.vnb.json` + HTML-fragment bundle exporter for `vlang-science.github.io`.
- Tooling & governance: `bin/test`, `tools/audit_public_docs.py`, `Makefile`, `dangerfile.js`,
  `.github/workflows/{ci,v-lint,danger,mega-linter}.yml`, `docs/ARCHITECTURE.md`,
  `docs/SANDBOX_SECURITY.md`, `docs/adr/ADR-001-studio-sandbox-and-reactive-dag.md`, 3 runnable
  examples, and `-prod` single-core benchmarks.
