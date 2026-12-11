# Contributing to Vlang Science Studio

Thank you for contributing to `vlang-science/studio`! Please read [`AGENTS.md`](AGENTS.md),
[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md), and
[`docs/SANDBOX_SECURITY.md`](docs/SANDBOX_SECURITY.md) before opening a pull request.

## Issue-First Policy (Danger.js Gate)

Every pull request must reference an existing GitHub issue using a linking keyword outside HTML
comments in the PR description (for example `Closes #12`, `Fixes #12`, or `Refs #12`). PRs opened
without a linked issue are automatically closed by `.github/workflows/danger.yml`.

## Local Development & Verification

1. Ensure `vsl`, `vtl`, `vql`, `vdl`, `vsciml`, and `vsim` are installed under `$HOME/.vmodules/`.
2. Run V commands from your `VMODULES` root (`~/.vmodules/`), never `.` inside the repository root:

```bash
v -no-parallel -cc gcc fmt -verify ./studio
v -no-parallel -cc gcc check-md -hide-warnings ./studio
python3 studio/tools/audit_public_docs.py --root studio --summary
node --test studio/.github/danger/dangerfile.test.mjs
./studio/bin/test
./studio/bin/test --prod
```

## Coding & Security Standards

- Document 100% of public declarations (`pub fn`, `pub struct`, `pub enum`, `pub type`,
  `pub interface`, `pub const`) with immediate `//` doc comments (`missing_public_docs=0`).
- Never introduce arbitrary shell execution, arbitrary `v run` codegen, or outbound network
  calls in notebook kernels.
- Keep all generated SVGs WCAG 2.2 AA compliant across light and dark themes.
