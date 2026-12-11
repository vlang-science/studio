# Maintainers & Maintenance Model

This document defines the ownership, triage/review SLA, release cadence, and CI cost model for
`vlang-science/studio`.

## Ownership & Governance

- **Organization:** [Vlang Science](https://github.com/vlang-science)
- **Primary Module:** `studio` (Vlang Science Studio: reactive notebook DAG, hard-sandboxed typed
  kernels, WCAG 2.2 AA SVG visualizers, localhost HTTP server & static bundle exporter)
- **Maintainer Team:** `@vlang-science/maintainers` (lead: `@ulises-jeremias`)

## Triage & Review SLA

| Activity | Target SLA | Notes |
|---|---|---|
| Sandbox / CSRF / XSS security reports | 72 hours initial acknowledgment | Private advisory workflow (`SECURITY.md`) |
| Bug reports & regression issues | 5 business days | Must include minimal V reproduction |
| Pull request first review | 7 business days | PRs must link a discussed issue (`Closes`/`Refs #n`) |
| Dependency / V toolchain bumps | 14 days | Verified against full sequential `bin/test` |

## Release Cadence

- **Versioning:** Independent Semantic Versioning (`v0.1.0`, `v0.2.0`, ...).
- **Dependencies:** `vsl@v0.2.0-beta.6`, `vtl@v0.2.0-beta.6`, `vql@v0.3.0`, `vdl@v0.1.0`,
  `vsciml@v0.1.0`, `vsim@v0.1.0` (zero direct `vpqc` dependency).
- **CI Cost Model:** Runs on standard `ubuntu-24.04` / `ubuntu-latest` hosted runners via
  sequential single-package `bin/test` (`VJOBS=1`) with path/concurrency controls.
