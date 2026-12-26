# Studio Sandbox & Public Portal Security Contract

## 1. Non-Negotiable `SandboxPolicy` Invariants

Every `core.Notebook` and `server.StudioHandler` enforces `core.SandboxPolicy`:

| Field | Required / Default | Enforcement |
|---|---|---|
| `allow_shell` | `false` (mandatory) | `validate_policy` fails if `true`; rejects shell kernels & subshell tokens |
| `allow_network` | `false` (mandatory) | `validate_policy` fails if `true`; rejects URL schemes (`http://`, `https://`, `file://`) |
| `allow_arbitrary_codegen` | `false` (mandatory) | `validate_policy` fails if `true`; only registered typed kernels execute |
| `max_cells` | `64` (hard cap `256`) | Checked in `add_cell`, `notebook_from_vnb_json`, and `run_notebook` |
| `max_output_bytes` | `1_048_576` (hard cap `16 MiB`) | Checked on every cell output before digest sealing |
| `timeout_ms` | `5000` (hard cap `60_000`) | Checked per cell using monotonic `time.new_stopwatch()` |

## 2. Localhost HTTP Server Protections (`server.StudioHandler`)

1. **Loopback-only binding by default:** `validate_server_config` rejects non-loopback hosts
   (`0.0.0.0`, external IPs) unless explicitly overridden.
2. **DNS-rebinding protection:** Rejects any `Host` header outside `127.0.0.1`, `localhost`, or
   `[::1]`.
3. **CSRF & Origin protection:** All state-changing routes (`POST`, `PUT`, `PATCH`, `DELETE`)
   require an `Origin` header present in `cfg.allowed_origins` and
   `Content-Type: application/json`.
4. **Hardened response headers:** Sets `X-Content-Type-Options: nosniff`,
   `X-Frame-Options: SAMEORIGIN`, `Referrer-Policy: no-referrer`, and `Content-Security-Policy`.

## 3. Public Portal Static Export (`server.export_static_bundle`)

Public websites (`https://vlang-science.github.io/`) MUST NEVER expose unrestricted native V
compilation or execution. `export_static_bundle` emits strictly precomputed cell outputs, escaped
HTML fragments (`encoding.html.escape`), WCAG 2.2 AA SVGs, and a passive
`<script type="application/json">` payload with zero executable JavaScript.

## 4. Multi-Window Vulpi v0.25.0 Isolation & Embedded Science-MCP

- `main`: Allowlisted Studio workbench commands + explicitly allowlisted Vulpi desktop plugins.
- `inspector`: Strictly read-only notebook/visualizer inspection (`terminal.*`, `sql.*`,
  `secure_storage.*` revoked).
- `mcp-app`: Zero-native-plugin sandbox permitted only to invoke bounded `studio.mcp.*` commands
  for embedded `ui://vlang-science/*` MCP Apps with `connect-src 'none'`.
- VSim kernels unconditionally enforce `simulation_only: true`, and VPQC kernels never export
  private keys.
