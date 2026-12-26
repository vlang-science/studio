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

Hard-sandboxed parallel reactive notebook DAG, visual node-flow pipeline workbench, **36 bounded
typed kernels** across all 10 Vlang Science domains, embedded **`science-mcp` v0.2.0** (32 bounded
tools + 10 WCAG 2.2 AA `ui://` MCP Apps), pure-V **WCAG 2.2 AA** visualizers (`vlib/svg`), native
**Vulpi `v0.25.0`** desktop app, loopback-only (`127.0.0.1`) HTTP studio server, and zero-execution
static portal / Jupyter `.ipynb` / PDF report exporter for V `0.5.3+`.

## Hard Sandbox & Security Guarantee

- **Zero Arbitrary Code Execution:** `core.SandboxPolicy` enforces `allow_shell=false`,
  `allow_network=false`, `allow_arbitrary_codegen=false`, `max_cells=64`,
  `max_output_bytes=1_048_576`, and `timeout_ms=5000`. Cells and visual pipeline nodes execute
  **only** registered deterministic typed kernels across all 10 Vlang Science domains (`vsl`,
  `vtl`, `vdl`, `vql`, `vpqc`, `llama`, `langchainv`, `vsciml`, `vsim`, `mcp`, `viz`, `docs`).
- **Zero Private-Key Export (`vpqc`):** Post-quantum self-tests and NIST IR 8547 migration audits
  never export private signing or decapsulation keys; ephemeral self-test key material is zeroized
  immediately and sensitive parameters are redacted via `vlib/x/secret`.
- **Multi-Window Capability Isolation:** Vulpi `v0.25.0` isolates `main` (workbench), `inspector`
  (read-only detached visualizer), and `mcp-app` (zero-native-plugin sandbox for `ui://` MCP Apps)
  with `require_sandbox: true`, `freeze_prototype: true`, and deny-by-default capabilities.
- **Safe Public Web Embeds:** `server.StudioHandler` binds exclusively to loopback `127.0.0.1`
  with `Host` and `Origin` CSRF validation, mounts embedded `science-mcp` at `/mcp` and
  `/.well-known/mcp/server-card.json`, and `server.export_static_bundle` emits precomputed HTML
  + `.vnb.json` fragments with zero executable `<script>` blocks for `vlang-science.github.io`.

## Installation

### Desktop App (Prebuilt Releases)

Download prebuilt desktop installers and archives from
[GitHub Releases](https://github.com/vlang-science/studio/releases):

#### Linux (`x86_64`)

- **AppImage** (universal portable executable):

  ```bash
  chmod +x studio-v0.2.0-linux-x86_64.AppImage
  ./studio-v0.2.0-linux-x86_64.AppImage
  ```

- **Debian / Ubuntu (`.deb`)**:

  ```bash
  sudo apt install ./studio_0.2.0_amd64.deb
  studio
  ```

- **Portable tarball (`.tar.gz`)**:

  ```bash
  tar -xzf studio-v0.2.0-linux-x86_64.tar.gz
  ./studio/bin/studio
  ```

> **Linux runtime requirements:** GTK 3 and WebKitGTK 4.1 (`libgtk-3-0`, `libwebkit2gtk-4.1-0` on
> Debian/Ubuntu; `gtk3`, `webkit2gtk-4.1` on Arch Linux).

#### macOS (Apple Silicon `arm64`)

1. Download `Studio-v0.2.0-macos-arm64.dmg` from
   [GitHub Releases](https://github.com/vlang-science/studio/releases).
2. Open the `.dmg` and drag `Studio.app` to `Applications`.
3. Because release builds are ad-hoc signed without an Apple Developer notarization ticket, remove
   the download quarantine attribute on first launch if macOS Gatekeeper prompts:

   ```bash
   xattr -cr /Applications/Studio.app
   open /Applications/Studio.app
   ```

#### Windows (`x86_64`)

- **Installer (`.exe`)**: Download and run `studio-v0.2.0-windows-x86_64-setup.exe`.
- **Portable (`.zip`)**: Download `studio-v0.2.0-windows-x86_64.zip`, extract it, and run
  `studio.exe` (keep `WebView2Loader.dll` in the same folder as `studio.exe`).

> **Windows runtime requirement:** Microsoft Edge WebView2 Runtime (preinstalled on Windows 11 and
> most Windows 10 systems).

#### Verifying Checksums & Provenance

Every release includes `SHA256SUMS`, a CycloneDX SBOM (`studio-<tag>-sbom.cdx.json`), and SLSA
build provenance attestations:

```bash
sha256sum -c SHA256SUMS --ignore-missing
gh attestation verify studio-v0.2.0-linux-x86_64.AppImage --repo vlang-science/studio
```

### V Library / Source Installation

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
  (`v run benchmarks/run_benchmarks.vsh`)
- PNG logo asset: [`assets/studio-logo.png`](assets/studio-logo.png)

## Verification

```bash
./bin/test
./bin/test --prod
v run tools/audit_public_docs.vsh --summary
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
