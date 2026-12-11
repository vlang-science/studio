# Security Policy

## Supported Versions

Security fixes target the latest release and the `main` branch of `vlang-science/studio`.

## Hard Sandbox & Threat Model

`vlang-science/studio` enforces a fail-closed execution boundary (`core.SandboxPolicy` and
`docs/SANDBOX_SECURITY.md`):

- `allow_shell: false`, `allow_network: false`, `allow_arbitrary_codegen: false` are mandatory.
- Notebook cells only dispatch to registered deterministic typed kernels.
- `server.StudioHandler` binds exclusively to loopback (`127.0.0.1`) by default and enforces
  `Host` loopback checks, `Origin` CSRF validation, `Content-Type` validation, and body-size caps.
- `server.export_static_bundle` produces static precomputed HTML/JSON fragments with zero
  executable `<script>` blocks for safe embedding on `vlang-science.github.io`.
- `viz/pqc_report.v` consumes read-only JSON summaries and never imports `vpqc` or holds secret
  keys.

## Reporting a Vulnerability

Please report suspected vulnerabilities (sandbox escapes, CSRF/Origin bypasses, SVG/HTML XSS
escapes, or resource-cap bypasses) via GitHub's Private Vulnerability Reporting feature on
`https://github.com/vlang-science/studio/security` rather than in public issues or pull requests.

Maintainers acknowledge private reports within 72 hours and publish fixes with regression tests.
