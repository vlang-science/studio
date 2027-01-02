# Changelog

All notable changes to `vlang-science/studio` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.3.1] - 2027-01-02

### Added
- **Witty `0.0.17` `libwitty-vt` Verification (`desktop/`, `.github/workflows/ci.yml`):**
  - Added SHA-256-verified `witty-terminal/witty` `0.0.17` (`libwitty-vt.so.0.1.0`)
    integration to Studio CI and `test_studio_terminal_witty_0_0_17_probe` in
    `desktop/desktop_test.v`, verified end-to-end against `vulpi.plugins.terminal`
    (`vulpi-apps/vulpi#321`).

### Changed
- Updated `v.mod` dependency pins to the latest stable Vlang Science releases
  (`vsl@v0.2.1`, `vtl@v0.2.1`, `vdl@v0.3.1`, `vsim@v0.2.1`, `vpqc@v0.5.1`,
  `vql@v0.4.0`, `langchainv@v0.3.0`, `vsciml@v0.1.2`, `science_mcp@v0.2.0`).

## [0.3.0] - 2026-12-26

### Added
- **Vulpi `v0.25.0` Native Desktop Upgrade (`desktop/`, `vulpi.config.json`):**
  - Multi-window capability isolation (`main`, read-only `inspector`, zero-native-plugin
    `mcp-app`) in `vulpi.config.json` and `desktop/vulpi.capabilities.json`.
  - Native file associations (`.vnb.json`, `.ipynb`, `.csv`, `.parquet`, `.arrow`, `.gguf`),
    `vlang-studio://` deep-link scheme, `require_sandbox: true`, `freeze_prototype: true`, and
    Ed25519 updater configuration.
  - Wired Vulpi `v0.25.0` plugins: `plugin-sql` SQLite Experiment & Run Tracker (versioned
    migrations + host-declared named statements on Unix, pure-V fallback on Windows),
    `plugin-storage`, `plugin-terminal` (confined `libwitty-vt` / builtin-v),
    `plugin-confinement`, `plugin-osinfo`, `plugin-power`, `plugin-i18n`, `plugin-deep-link`,
    `GrantRegistry`, `AssetRegistry`, and `BinaryStore`.
  - Migrated `desktop/frontend/` to official `@vulpi-apps/*` `0.25.0` packages with automatic
    loopback HTTP fallback for browser mode (`studio --serve`).
- **Embedded `vlang-science/science-mcp` v0.2.0 (`server/`, `desktop/`):**
  - Mounted `science_mcp.server.ScienceMCPServer` in-process on `/mcp`, `/mcp/server-card`, and
    `/.well-known/mcp/server-card.json`, exposing all 32 bounded tools and 10 embedded
    WCAG 2.2 AA `ui://vlang-science/*` MCP Apps.
- **Core Reactive Engine & Visual Pipelines (`core/`, `viz/`):**
  - Parallel DAG reactive scheduler (`core/scheduler.v`) using `sync.with_task_group`,
    cooperative `CancellationToken`, and streaming `ProgressEvent` callbacks.
  - Collaborative CRDT cell text buffers (`core/crdt.v`) backed by `datatypes.crdt.TextCRDT`.
  - Visual Node-Flow Pipeline engine (`core/pipeline.v`) with cycle detection, topological
    execution, bidirectional `VisualPipeline <-> Notebook` conversion, and 10 curated 1-click
    starter templates covering every Vlang Science domain.
  - Bidirectional Jupyter nbformat v4.5 `.ipynb` importer/exporter (`core/ipynb.v`) preserving
    hard `SandboxPolicy` invariants.
  - Expanded typed kernel catalog from 12 to 36 bounded kernels spanning VSL, VTL, VDL, VQL,
    VPQC (zero-secret), llama.v, LangChainV, VSciML, VSim (`simulation_only: true`), Science-MCP,
    Viz, and Docs.
  - Added `vlib/svg` chart and rasterizer engine (`viz/svg_engine.v`) and print-ready HTML/PDF
    report exporter (`server/exporter.v`).
- **WCAG 2.2 AA 6-Tab Workbench UI (`desktop/frontend/`):**
  - Ecosystem Hub and 10-Domain Starter Gallery, Visual Node-Flow Pipeline Canvas, Reactive
    Notebook, Experiment and Run Tracker, Embedded AI and MCP Apps Panel, Security and
    Diagnostics, collapsible Witty Terminal drawer, Command Palette (`Ctrl/Cmd+K`), and
    Light/Dark/High-Contrast themes.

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
