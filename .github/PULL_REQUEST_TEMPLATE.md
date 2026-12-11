## Linked Issue
<!--
Required by Danger.js: a closing/reference keyword followed by the issue, on its own line.
Accepted: Closes|Fixes|Resolves|Refs|Part of + #123, owner/repo#123, or a full issue URL.
A bare #123 or a PR number in the title does not count. Text in HTML comments is ignored.
-->
Closes #

## Summary
<!-- Describe what this PR changes and why. -->

## Sandbox, DAG & Accessibility
- [ ] Changes fit into canonical modules documented in `AGENTS.md` and `docs/ARCHITECTURE.md`.
- [ ] `SandboxPolicy` invariants remain intact (`allow_shell=false`, `allow_network=false`,
      `allow_arbitrary_codegen=false`).
- [ ] Zero direct dependency on `vpqc` runtime secrets; read-only PQC reports only.
- [ ] Any generated SVGs satisfy WCAG 2.2 AA (`role="img"`, `<title>`, `<desc>`,
      light/dark contrast >= 4.5:1 text / >= 3:1 graphical).

## Verification Checklist
- [ ] `v fmt -verify` passes on changed `.v` files
- [ ] `python3 tools/audit_public_docs.py --summary` reports `missing_public_docs=0`
- [ ] Sequential package tests (`./bin/test`) pass locally (default and `--prod`)
- [ ] `v check-md -hide-warnings` passes on modified Markdown files
- [ ] `node --test .github/danger/dangerfile.test.mjs` passes
