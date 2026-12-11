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
