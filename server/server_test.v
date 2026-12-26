module server

import net.http
import studio.core

fn sample_notebook() core.Notebook {
	mut nb := core.new_notebook(id: 'srv-nb', title: 'Server Test Notebook') or { panic(err) }
	nb.add_cell(core.Cell{
		id:     'stats'
		title:  'Sample Stats'
		kind:   .vsl_stats
		kernel: 'vsl.stats_summary'
		params: {
			'values': '10,20,30,40'
		}
	}) or { panic(err) }
	return nb
}

fn test_server_config_blocks_non_loopback_by_default() {
	if _ := validate_server_config(ServerConfig{
		host: '0.0.0.0'
	})
	{
		assert false, 'expected non-loopback 0.0.0.0 to be rejected by default'
	}
	nb := sample_notebook()
	srv := new_http_server(ServerConfig{}, nb) or { panic(err) }
	assert srv.addr == '127.0.0.1:8765'
	assert srv.status() == .closed
}

fn test_handler_get_routes_and_security_headers() {
	mut handler := new_studio_handler(ServerConfig{}, sample_notebook()) or { panic(err) }
	req := http.Request{
		method: .get
		url:    '/health'
		header: http.new_header_from_map({
			.host: '127.0.0.1:8765'
		})
	}
	res := handler.handle(req)
	assert res.status_code == 200
	assert res.body.contains('"allow_shell":false')
	assert res.header.get(.x_content_type_options) or { '' } == 'nosniff'
	assert res.header.get(.x_frame_options) or { '' } == 'SAMEORIGIN'

	res_kernels := handler.handle(http.Request{
		method: .get
		url:    '/api/kernels'
		header: http.new_header_from_map({
			.host: 'localhost:8765'
		})
	})
	assert res_kernels.status_code == 200
	assert res_kernels.body.contains('vql.qec_steane')
}

fn test_handler_csrf_origin_and_host_validation() {
	mut handler := new_studio_handler(ServerConfig{}, sample_notebook()) or { panic(err) }

	// Missing Origin on POST -> 403
	res_no_origin := handler.handle(http.Request{
		method: .post
		url:    '/api/notebook/run'
		header: http.new_header_from_map({
			.host:         '127.0.0.1:8765'
			.content_type: 'application/json'
		})
		data:   '{}'
	})
	assert res_no_origin.status_code == 403

	// Evil cross-origin -> 403
	res_bad_origin := handler.handle(http.Request{
		method: .post
		url:    '/api/notebook/run'
		header: http.new_header_from_map({
			.host:         '127.0.0.1:8765'
			.origin:       'https://evil.example'
			.content_type: 'application/json'
		})
		data:   '{}'
	})
	assert res_bad_origin.status_code == 403

	// DNS rebinding Host -> 403
	res_bad_host := handler.handle(http.Request{
		method: .get
		url:    '/health'
		header: http.new_header_from_map({
			.host: 'evil.example:8765'
		})
	})
	assert res_bad_host.status_code == 403
}

fn test_handler_runs_notebook_and_enforces_sandbox() {
	mut handler := new_studio_handler(ServerConfig{}, sample_notebook()) or { panic(err) }
	res_ok := handler.handle(http.Request{
		method: .post
		url:    '/api/notebook/run'
		header: http.new_header_from_map({
			.host:         '127.0.0.1:8765'
			.origin:       'http://127.0.0.1:8765'
			.content_type: 'application/json'
		})
		data:   '{"only_dirty":true}'
	})
	assert res_ok.status_code == 200
	assert res_ok.body.contains('mean=25.0000')

	// Attempt injection via update_params -> 403 Forbidden
	res_inject := handler.handle(http.Request{
		method: .post
		url:    '/api/notebook/run'
		header: http.new_header_from_map({
			.host:         '127.0.0.1:8765'
			.origin:       'http://127.0.0.1:8765'
			.content_type: 'application/json'
		})
		data:   '{"update_cell_id":"stats","update_params":{"values":"$(whoami)"}}'
	})
	assert res_inject.status_code == 403

	// Read-only PQC report SVG route
	pqc_json := '{"target":"api","standard":"NIST IR 8547","findings":[],"summary":{"total":0,"quantum_vulnerable":0,"quantum_weakened":0,"pqc_standardized":2,"hybrid_recommended":0,"migration_required":false,"files_scanned":3,"truncated":false}}'
	res_pqc := handler.handle(http.Request{
		method: .post
		url:    '/api/viz/pqc'
		header: http.new_header_from_map({
			.host:         '127.0.0.1:8765'
			.origin:       'http://localhost:8765'
			.content_type: 'application/json'
		})
		data:   pqc_json
	})
	assert res_pqc.status_code == 200
	assert res_pqc.body.contains('PQC READY')
}

fn test_static_bundle_exporter_safe_for_portal() {
	mut nb := sample_notebook()
	nb.add_cell(core.Cell{
		id:     'bloch'
		title:  'Qubit Superposition <H>'
		kind:   .vql_bloch
		kernel: 'vql.bloch_circuit'
		params: {
			'theta': '1.5707963'
			'phi':   '0.0'
		}
	}) or { panic(err) }

	bundle := export_static_bundle(nb, embed_title: 'Portal Demo') or { panic(err) }
	assert bundle.bundle_sha256.len == 64
	assert bundle.manifest_json.contains('"execution_mode":"static-precomputed"')
	assert bundle.html_fragment.contains('Zero Unrestricted Native Execution')
	assert bundle.html_fragment.contains('Qubit Superposition &lt;H&gt;')
	assert bundle.html_fragment.contains('<script type="application/json" class="vnb-notebook-data">')
	assert !bundle.html_fragment.contains('<script>')
}

fn test_untrusted_vnb_json_svg_xss_cannot_bypass_execution_or_exporter() {
	mut nb := sample_notebook()
	core.run_notebook(mut nb, false) or { panic(err) }
	raw_vnb := nb.to_vnb_json()
	evil_svg := '<svg onload=alert(1)><script>alert(1)</script></svg>'
	crafted_vnb := raw_vnb.replace('"svg": ""', '"svg": "${evil_svg}"')
	assert crafted_vnb != raw_vnb

	// 1. Loaded via core.notebook_from_vnb_json -> cleared & dirty -> export_static_bundle recomputes cleanly
	loaded := core.notebook_from_vnb_json(crafted_vnb) or { panic(err) }
	bundle := export_static_bundle(loaded, embed_title: 'Clean Recompute') or { panic(err) }
	assert !bundle.html_fragment.contains('onload=')
	assert !bundle.html_fragment.contains('<script>alert(1)</script>')

	// 2. Submitting crafted .vnb.json to POST /api/notebook/run forces re-execution and drops XSS
	mut handler := new_studio_handler(ServerConfig{}, sample_notebook()) or { panic(err) }
	escaped_inner := crafted_vnb.replace('\\', '\\\\').replace('"', '\\"').replace('\n',
		'\\n')
	res := handler.handle(http.Request{
		method: .post
		url:    '/api/notebook/run'
		header: http.new_header_from_map({
			.host:         '127.0.0.1:8765'
			.origin:       'http://127.0.0.1:8765'
			.content_type: 'application/json'
		})
		data:   '{"only_dirty":true,"notebook_json":"${escaped_inner}"}'
	})
	assert res.status_code == 200
	assert !res.body.contains('onload=alert(1)')
	assert !res.body.contains('<script>alert(1)</script>')

	// 3. Direct validate_safe_svg defense rejects active SVG payloads
	if _ := validate_safe_svg(evil_svg) {
		assert false, 'expected validate_safe_svg to reject script/onload payload'
	}
	if _ := validate_safe_svg('<svg ONCLICK="evil()"></svg>') {
		assert false, 'expected validate_safe_svg to reject inline event handler'
	}

	// 4. Manifest JSON properly escapes notebook id quotes
	mut nb_quote := core.new_notebook(id: 'nb-"quoted"') or { panic(err) }
	nb_quote.add_cell(core.Cell{
		id:     'm'
		kind:   .markdown
		kernel: 'markdown.render'
		source: 'Safe text'
	}) or { panic(err) }
	b_quote := export_static_bundle(nb_quote) or { panic(err) }
	assert b_quote.manifest_json.contains('nb-\\"quoted\\"')
}

fn test_safe_markdown_html_rendering_and_xss_stripping() {
	md := '# Studio Heading\n\n| Col | Val |\n|---|---|\n| a | **bold** |\n\n<img src=x onerror=alert(1)>'
	rendered := render_safe_markdown_html(md)
	assert rendered.contains('<h1>Studio Heading</h1>')
	assert rendered.contains('<table>')
	assert rendered.contains('<strong>bold</strong>')
	assert !rendered.contains('onerror=')
	assert !rendered.contains('<img')

	mut nb := core.new_notebook(id: 'md-export') or { panic(err) }
	nb.add_cell(core.Cell{
		id:     'notes'
		title:  'Notes'
		kind:   .markdown
		kernel: 'markdown.render'
		source: '## Summary\n\n- [x] Verified **GFM** rendering'
	}) or { panic(err) }
	bundle := export_static_bundle(nb) or { panic(err) }
	assert bundle.html_fragment.contains('<div class="vnb-cell-markdown">')
	assert bundle.html_fragment.contains('<h2>Summary</h2>')
	assert bundle.html_fragment.contains('<strong>GFM</strong>')
}

fn test_embedded_science_mcp_routes_templates_pipeline_and_print_report() {
	mut handler := new_studio_handler(ServerConfig{}, sample_notebook()) or { panic(err) }

	// /.well-known/mcp/server-card.json and /mcp/server-card
	res_wk := handler.handle(http.Request{
		method: .get
		url:    '/.well-known/mcp/server-card.json'
		header: http.new_header_from_map({
			.host: '127.0.0.1:8765'
		})
	})
	assert res_wk.status_code == 200
	assert res_wk.body.contains('science-mcp')

	res_card := handler.handle(http.Request{
		method: .get
		url:    '/mcp/server-card'
		header: http.new_header_from_map({
			.host: '127.0.0.1:8765'
		})
	})
	assert res_card.status_code == 200
	assert res_card.body.contains('science-mcp')

	// /api/mcp/tools (32 tools) & /api/mcp/ui (10 MCP Apps) & /api/mcp/call
	res_tools := handler.handle(http.Request{
		method: .get
		url:    '/api/mcp/tools'
		header: http.new_header_from_map({
			.host: '127.0.0.1:8765'
		})
	})
	assert res_tools.status_code == 200
	assert res_tools.body.contains('vsl_solve_linear')
	assert res_tools.body.contains('vpqc_params_selftest')

	res_ui := handler.handle(http.Request{
		method: .get
		url:    '/api/mcp/ui/vql'
		header: http.new_header_from_map({
			.host: '127.0.0.1:8765'
		})
	})
	assert res_ui.status_code == 200
	assert res_ui.body.contains('<!doctype html>') || res_ui.body.contains('<!DOCTYPE html>')

	res_call := handler.handle(http.Request{
		method: .post
		url:    '/api/mcp/call'
		header: http.new_header_from_map({
			.host:         '127.0.0.1:8765'
			.origin:       'http://127.0.0.1:8765'
			.content_type: 'application/json'
		})
		data:   '{"name":"vpqc_params_selftest","arguments":"{\\"scheme\\":\\"ml-kem-768\\",\\"run_selftest\\":true}"}'
	})
	assert res_call.status_code == 200
	assert res_call.body.to_lower().contains('ml-kem-768')

	// /api/templates and /api/templates/load
	res_tpls := handler.handle(http.Request{
		method: .get
		url:    '/api/templates'
		header: http.new_header_from_map({
			.host: '127.0.0.1:8765'
		})
	})
	assert res_tpls.status_code == 200
	assert res_tpls.body.contains('tpl-vql-quantum-qec')

	// /api/notebook/export-report & /api/notebook/export-ipynb
	res_rep := handler.handle(http.Request{
		method: .get
		url:    '/api/notebook/export-report'
		header: http.new_header_from_map({
			.host: '127.0.0.1:8765'
		})
	})
	assert res_rep.status_code == 200
	assert res_rep.body.contains('@media print')

	res_ipynb := handler.handle(http.Request{
		method: .get
		url:    '/api/notebook/export-ipynb'
		header: http.new_header_from_map({
			.host: '127.0.0.1:8765'
		})
	})
	assert res_ipynb.status_code == 200
	assert res_ipynb.body.contains('"nbformat": 4')
}
