module server

import crypto.sha256
import encoding.html
import json2
import strings
import studio.core
import studio.viz
import x.markdown

// BundleExportConfig configures static `.vnb.json` and HTML-fragment export for `vlang-science.github.io`.
@[params]
pub struct BundleExportConfig {
pub:
	embed_title          string
	include_svg_previews bool          = true
	theme                viz.ThemeMode = .auto
}

// StaticBundle holds precomputed, read-only notebook artifacts safe for public static websites.
pub struct StaticBundle {
pub:
	vnb_json      string
	html_fragment string
	manifest_json string
	bundle_sha256 string
}

struct StaticBundleManifest {
	schema_version          string
	notebook_id             string
	cell_count              int
	execution_mode          string
	allow_shell             bool
	allow_network           bool
	allow_arbitrary_codegen bool
	bundle_sha256           string
}

fn escape_json_for_script_tag(json_str string) string {
	return json_str.replace('</', '<\\/')
}

fn has_inline_event_handler(lower_svg string) bool {
	bytes := lower_svg.bytes()
	mut i := 0
	for i + 3 < bytes.len {
		is_boundary := i == 0 || bytes[i - 1] in [` `, `\t`, `\n`, `\r`, `/`, `<`]
		if is_boundary && bytes[i] == `o` && bytes[i + 1] == `n` {
			mut j := i + 2
			for j < bytes.len && bytes[j] >= `a` && bytes[j] <= `z` {
				j++
			}
			if j > i + 2 {
				for j < bytes.len && bytes[j] in [` `, `\t`, `\n`, `\r`] {
					j++
				}
				if j < bytes.len && bytes[j] == `=` {
					return true
				}
			}
		}
		i++
	}
	return false
}

// validate_safe_svg rejects active scripting elements, event handlers, or external scheme payloads inside SVG.
pub fn validate_safe_svg(svg string) ! {
	trimmed := svg.trim_space()
	if trimmed.len == 0 {
		return
	}
	lower := trimmed.to_lower()
	if !(lower.starts_with('<?xml') || lower.starts_with('<svg')) || !lower.contains('</svg>') {
		return error('exporter: invalid SVG root envelope')
	}
	for bad in ['<script', '</script', '<iframe', '<object', '<embed', '<foreignobject', 'javascript:',
		'vbscript:', 'data:text/html'] {
		if lower.contains(bad) {
			return error('exporter: disallowed active SVG token `${bad}`')
		}
	}
	if has_inline_event_handler(lower) {
		return error('exporter: disallowed inline event handler attribute in SVG')
	}
}

// render_safe_markdown_html renders CommonMark + GFM markdown to HTML with raw HTML stripped (`unsafe_: false`).
pub fn render_safe_markdown_html(src string) string {
	return markdown.to_html(src,
		extensions:    markdown.gfm()
		renderer_opts: markdown.RendererOptions{
			unsafe_: false
		}
	).trim_space()
}

// export_static_bundle executes cells under `SandboxPolicy` and emits a zero-execution static HTML+JSON bundle.
pub fn export_static_bundle(nb core.Notebook, cfg BundleExportConfig) !StaticBundle {
	core.validate_policy(nb.policy)!
	mut work := core.Notebook{
		id:             nb.id
		schema_version: nb.schema_version
		title:          nb.title
		description:    nb.description
		policy:         nb.policy
		cells:          nb.cells.clone()
		metadata:       nb.metadata.clone()
	}
	// Always recompute all cells from registered typed kernels under SandboxPolicy before HTML emission.
	core.run_notebook(mut work, false)!
	vnb := work.to_vnb_json()
	title := if cfg.embed_title.trim_space().len > 0 { cfg.embed_title } else { work.title }

	mut sb := strings.new_builder(4096)
	sb.writeln('<section class="vnb-studio-bundle" data-schema="${html.escape(work.schema_version)}" data-execution-mode="static-precomputed" aria-label="${html.escape(title)}">')
	sb.writeln('  <header class="vnb-bundle-header">')
	sb.writeln('    <h2>${html.escape(title)}</h2>')
	sb.writeln('    <p class="vnb-bundle-desc">${html.escape(work.description)}</p>')
	sb.writeln('    <p class="vnb-sandbox-badge">Static Precomputed Bundle &middot; Zero Unrestricted Native Execution</p>')
	sb.writeln('  </header>')

	for c in work.cells {
		deps := if c.depends_on.len == 0 { 'root' } else { c.depends_on.join(', ') }
		sb.writeln('  <article class="vnb-cell" data-cell-id="${html.escape(c.id)}" data-kernel="${html.escape(c.kernel)}">')
		sb.writeln('    <div class="vnb-cell-meta"><strong>${html.escape(if c.title.len > 0 {
			c.title
		} else {
			c.id
		})}</strong> <code>${html.escape(c.kernel)}</code> <span>deps: ${html.escape(deps)}</span></div>')
		if c.output.text.len > 0 {
			if c.kernel == 'markdown.render' {
				sb.writeln('    <div class="vnb-cell-markdown">${render_safe_markdown_html(c.output.text)}</div>')
			} else {
				sb.writeln('    <pre class="vnb-cell-text">${html.escape(c.output.text)}</pre>')
			}
		}
		if cfg.include_svg_previews && c.output.svg.len > 0 {
			validate_safe_svg(c.output.svg)!
			sb.writeln('    <div class="vnb-cell-svg">${c.output.svg}</div>')
		}
		sb.writeln('    <footer class="vnb-cell-digest">sha256: <code>${html.escape(c.output.digest_sha256)}</code></footer>')
		sb.writeln('  </article>')
	}

	sb.writeln('  <script type="application/json" class="vnb-notebook-data">${escape_json_for_script_tag(vnb)}</script>')
	sb.writeln('</section>')

	fragment := sb.str()
	digest := sha256.hexhash('${vnb}\n---\n${fragment}')
	manifest := json2.encode(StaticBundleManifest{
		schema_version:          work.schema_version
		notebook_id:             work.id
		cell_count:              work.cells.len
		execution_mode:          'static-precomputed'
		allow_shell:             false
		allow_network:           false
		allow_arbitrary_codegen: false
		bundle_sha256:           digest
	})
	return StaticBundle{
		vnb_json:      vnb
		html_fragment: fragment
		manifest_json: manifest
		bundle_sha256: digest
	}
}

// export_print_report_html exports a self-contained print-ready HTML/PDF scientific lab report
// with `@media print` typography and zero executable JavaScript.
pub fn export_print_report_html(nb core.Notebook, cfg BundleExportConfig) !string {
	bundle := export_static_bundle(nb, cfg)!
	title := if cfg.embed_title.trim_space().len > 0 { cfg.embed_title } else { nb.title }
	mut sb := strings.new_builder(bundle.html_fragment.len + 1024)
	sb.writeln('<!doctype html>')
	sb.writeln('<html lang="en">')
	sb.writeln('<head>')
	sb.writeln('  <meta charset="utf-8" />')
	sb.writeln('  <meta name="viewport" content="width=device-width, initial-scale=1.0" />')
	sb.writeln('  <title>${html.escape(title)} - Scientific Lab Report</title>')
	sb.writeln('  <style>')
	sb.writeln('    body { font-family: ui-sans-serif, system-ui, -apple-system, sans-serif; color: #0f172a; background: #ffffff; margin: 2rem auto; max-width: 960px; line-height: 1.5; }')
	sb.writeln('    .vnb-bundle-header { border-bottom: 2px solid #0f172a; padding-bottom: 1rem; margin-bottom: 1.5rem; }')
	sb.writeln('    .vnb-sandbox-badge { display: inline-block; background: #e0f2fe; color: #0c4a6e; padding: 0.25rem 0.6rem; border-radius: 6px; font-size: 0.85rem; font-weight: 600; }')
	sb.writeln('    .vnb-cell { border: 1px solid #cbd5e1; border-radius: 8px; padding: 1rem; margin-bottom: 1.25rem; page-break-inside: avoid; }')
	sb.writeln('    .vnb-cell-meta { margin-bottom: 0.5rem; font-size: 0.9rem; color: #334155; }')
	sb.writeln('    .vnb-cell-text { background: #f8fafc; padding: 0.75rem; border-radius: 6px; overflow-x: auto; font-size: 0.85rem; }')
	sb.writeln('    .vnb-cell-svg svg { max-width: 100%; height: auto; display: block; margin: 0.5rem auto; }')
	sb.writeln('    .vnb-cell-digest { margin-top: 0.5rem; font-size: 0.75rem; color: #475569; }')
	sb.writeln('    @media print { body { margin: 0.5in; max-width: none; } .vnb-cell { border-color: #94a3b8; } }')
	sb.writeln('  </style>')
	sb.writeln('</head>')
	sb.writeln('<body>')
	sb.writeln(bundle.html_fragment)
	sb.writeln('</body>')
	sb.writeln('</html>')
	return sb.str()
}
