# Studio Architecture Guide

This document defines the package layout, ecosystem DAG boundaries, reactive notebook model, and
WCAG 2.2 AA visualization pipeline of `vlang-science/studio`.

## 1. Ecosystem DAG Placement

```text
  vsl, vtl, vql, vdl, vsciml, vsim        V 0.5.3 vlib (net.http, json2, encoding.html, crypto.sha256)
                 │                                       │
                 └───────────────────┬───────────────────┘
                                     ▼
                         vlang-science/studio
                  ┌──────────────────┼──────────────────┐
                  ▼                  ▼                  ▼
                viz/               core/              server/
         (pure-V WCAG SVGs)  (DAG + SandboxPolicy) (127.0.0.1 + export)
```

- Internal dependencies are strictly acyclic: `viz` depends only on V stdlib; `core` imports `viz`
  and the 6 ecosystem packages (`vsl`, `vtl`, `vql`, `vdl`, `vsciml`, `vsim`); `server` imports
  `core`, `viz`, and `vlib/net.http`.
- `studio` **never** imports `vpqc`; `viz/pqc_report.v` parses read-only JSON matching the
  `vpqc.migration.InventoryReport` schema.

## 2. Package Responsibilities

- **`viz/`**: Generates WCAG 2.2 AA SVGs (`role="img"`, `<title>`, `<desc>`, light/dark CSS
  custom properties, >= 4.5:1 text contrast, >= 3:1 graphical contrast) with `encoding.html.escape`
  sanitization and mathematical contrast verification helpers.
- **`core/`**: Implements `Notebook`, `Cell`, Kahn's topological sort with deterministic ordering,
  cycle & missing-dependency rejection, transitive `invalidate_downstream`, `.vnb.json`
  serialization, and `SandboxPolicy` validation around registered typed kernels.
- **`server/`**: Implements `StudioHandler` (loopback `127.0.0.1` bind default, `Host` and
  `Origin` CSRF rejection, `Content-Type` enforcement, security headers) and `export_static_bundle`
  for zero-execution static HTML + `.vnb.json` portal embeds.
