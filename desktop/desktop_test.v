module desktop

import json2
import os
import studio.core
import vulpi.ipc
import vulpi.plugins.terminal as vterm
import vulpi.runtime
import vulpi.webview

fn make_temp_storage_dir(tag string) string {
	dir := os.join_path(os.temp_dir(), 'studio_desktop_test_${tag}_${os.getpid()}')
	os.rmdir_all(dir) or {}
	return dir
}

fn test_default_storage_dir_returns_app_subdirectory() {
	dir := default_storage_dir()
	assert dir.len > 0
	assert dir.ends_with('vlang-science-studio')
}

fn test_embedded_assets_protocol_csp_and_traversal_rejection() {
	mut reg := webview.new_protocol_registry()
	register_embedded_assets_on(mut reg)!

	resp := reg.resolve_uri('vulpi://app/index.html')!
	assert resp.status == 200
	assert resp.mime_type.contains('text/html')
	assert resp.body.bytestr().contains('Vlang Science Studio')
	assert resp.headers['Content-Security-Policy'] == studio_csp
	assert resp.headers['X-Content-Type-Options'] == 'nosniff'

	js_resp := reg.resolve_uri('vulpi://app/assets/studio.js')!
	assert js_resp.status == 200
	assert js_resp.mime_type.contains('javascript')
	assert js_resp.body.len > 100

	css_resp := reg.resolve_uri('vulpi://app/assets/studio.css')!
	assert css_resp.status == 200
	assert css_resp.mime_type.contains('text/css')
	assert css_resp.body.len > 100

	// Reject directory traversal attempts
	mut traversal_rejected := false
	reg.resolve_uri('vulpi://app/../core/policy.v') or { traversal_rejected = true }
	assert traversal_rejected

	mut encoded_traversal_rejected := false
	reg.resolve_uri('vulpi://app/%2e%2e/v.mod') or { encoded_traversal_rejected = true }
	assert encoded_traversal_rejected
}

fn test_headless_mock_backend_lifecycle_and_smoke() {
	storage_dir := make_temp_storage_dir('smoke')
	defer { os.rmdir_all(storage_dir) or {} }

	mut app := new_studio_desktop_app(storage_dir: storage_dir)!
	mut mock := runtime.MockBackend{}
	health_json := app.run_headless_smoke(mut mock)!
	assert mock.created_count() == 1
	assert mock.destroyed_count() == 1
	assert health_json.contains('"status":"ok"')
	assert health_json.contains('"kernel_count":36')
	assert health_json.contains('"mcp_tool_count":32')
	assert health_json.contains('"mcp_ui_count":10')
	assert health_json.contains('"allow_shell":false')
	assert health_json.contains('"allow_network":false')
	assert health_json.contains('"allow_arbitrary_codegen":false')
}

fn test_capability_deny_by_default_and_origin_window_isolation() {
	storage_dir := make_temp_storage_dir('caps')
	defer { os.rmdir_all(storage_dir) or {} }

	mut app := new_studio_desktop_app(storage_dir: storage_dir)!

	// Disallowed native commands fail closed before router dispatch
	for denied_cmd in ['fs.read', 'fs.write', 'http.request', 'shell.exec', 'os.system', 'unknown.cmd'] {
		raw := ipc.encode_message(ipc.new_message('cap-${denied_cmd}', denied_cmd, '{}'))
		out := app.dispatch_bridge_message(raw, studio_window_name, app_origin)
		assert !out.ok
		assert out.error_msg.contains('capability denied')
	}

	// Wrong origin fails closed even for allowed command
	for bad_origin in ['https://evil.example', 'http://localhost:5173', 'file://', ''] {
		raw := ipc.encode_message(ipc.new_message('orig-1', 'studio.health', ''))
		out := app.dispatch_bridge_message(raw, studio_window_name, bad_origin)
		assert !out.ok
		assert out.error_msg.contains('capability denied')
	}

	// Wrong window fails closed
	raw_win := ipc.encode_message(ipc.new_message('win-1', 'studio.health', ''))
	out_win := app.dispatch_bridge_message(raw_win, 'popup', app_origin)
	assert !out_win.ok
	assert out_win.error_msg.contains('capability denied')

	// Exact window + vulpi://app origin succeeds
	raw_ok := ipc.encode_message(ipc.new_message('ok-1', 'studio.health', ''))
	out_ok := app.dispatch_bridge_message(raw_ok, studio_window_name, app_origin)
	assert out_ok.ok
	assert out_ok.result.contains('"app_id":"io.vlangscience.studio"')

	// Inspector window gets read-only studio.notebook.get but is denied terminal & sql
	insp_ok := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('insp-1',
		'studio.notebook.get', '')), inspector_window_name, app_origin)
	assert insp_ok.ok
	insp_denied := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('insp-2',
		'terminal.spawn', '{}')), inspector_window_name, app_origin)
	assert !insp_denied.ok
	assert insp_denied.error_msg.contains('capability denied')

	// MCP App ChildWebview window can call MCP tools/UI but has zero native plugins
	mcp_ok := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('mcp-1',
		'studio.mcp.list_tools', '')), mcp_app_window_name, app_origin)
	assert mcp_ok.ok
	assert mcp_ok.result.contains('vsl_solve_linear')
	for forbidden_native in ['terminal.spawn', 'sql.query', 'dialog.open', 'clipboard.read_text',
		'store.set', 'storage.set'] {
		mcp_denied := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('mcp-deny',
			forbidden_native, '{}')), mcp_app_window_name, app_origin)
		assert !mcp_denied.ok
		assert mcp_denied.error_msg.contains('capability denied')
	}
}

fn test_vulpi_v025_plugins_sql_experiments_mcp_apps_templates_and_crdt() {
	storage_dir := make_temp_storage_dir('v025')
	defer { os.rmdir_all(storage_dir) or {} }

	mut app := new_studio_desktop_app(storage_dir: storage_dir)!
	defer {
		if app.experiments != unsafe { nil } {
			app.experiments.close()
		}
	}

	// Templates & pipeline IPC
	tpl_res := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('t-1',
		'studio.templates.list', '')), studio_window_name, app_origin)
	assert tpl_res.ok
	assert tpl_res.result.contains('tpl-vpqc-audit-selftest')

	load_tpl := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('t-2',
		'studio.templates.load', '{"template_id":"tpl-vpqc-audit-selftest"}')), studio_window_name,
		app_origin)
	assert load_tpl.ok

	// Experiment tracker recorded the run (backed by plugin-sql on Unix)
	exp_res := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('e-1',
		'studio.experiments.list', '')), studio_window_name, app_origin)
	assert exp_res.ok
	assert exp_res.result.contains('tpl-vpqc-audit-selftest')

	// Embedded Science-MCP tool call + UI resource + Server Card
	call_res := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('m-1',
		'studio.mcp.call_tool', '{"name":"vsl_solve_linear","arguments":"{\\"a\\":[[2,0],[0,4]],\\"b\\":[6,8]}"}')),
		studio_window_name, app_origin)
	assert call_res.ok
	assert call_res.result.contains('vsl_solve_linear')

	ui_res := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('m-2',
		'studio.mcp.read_ui', '{"slug":"vql"}')), studio_window_name, app_origin)
	assert ui_res.ok
	assert ui_res.result.contains('connect-src')

	card_res := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('m-3',
		'studio.mcp.server_card', '')), studio_window_name, app_origin)
	assert card_res.ok
	assert card_res.result.contains('science-mcp')

	// Vulpi v0.25.0 plugin adapters: terminal.engine_info, confinement.capabilities, os.info, sql.list_statements
	term_info := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('v-1',
		'terminal.engine_info', '{}')), studio_window_name, app_origin)
	assert term_info.ok
	assert term_info.result.contains('backend')

	conf_res := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('v-2',
		'confinement.capabilities', '{}')), studio_window_name, app_origin)
	assert conf_res.ok

	os_res := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('v-3', 'os.info',
		'{}')), studio_window_name, app_origin)
	assert os_res.ok

	$if !windows {
		sql_stmts := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('v-4',
			'sql.list_statements', '{"db":"studio"}')), studio_window_name, app_origin)
		assert sql_stmts.ok
		assert sql_stmts.result.contains('list_runs')
	}

	// Jupyter .ipynb export & print report export
	ipynb_res := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('ip-1',
		'studio.notebook.export_ipynb', '')), studio_window_name, app_origin)
	assert ipynb_res.ok
	assert ipynb_res.result.contains('"nbformat": 4')

	rep_res := app.dispatch_bridge_message(ipc.encode_message(ipc.new_message('rp-1',
		'studio.notebook.export_report', '')), studio_window_name, app_origin)
	assert rep_res.ok
	assert rep_res.result.contains('@media print')
}

fn test_reactive_dag_ipc_add_update_run_and_static_export() {
	storage_dir := make_temp_storage_dir('dag')
	defer { os.rmdir_all(storage_dir) or {} }

	mut app := new_studio_desktop_app(storage_dir: storage_dir)!

	// List all 12 kernels
	k_msg := ipc.encode_message(ipc.new_message('k-1', 'studio.kernels.list', ''))
	k_out := app.dispatch_bridge_message(k_msg, studio_window_name, app_origin)
	assert k_out.ok
	assert k_out.result.contains('vsl.ode_harmonic')
	assert k_out.result.contains('vql.qec_steane')
	assert k_out.result.contains('vsim.cartpole_lqr')

	// Add a downstream line plot depending on ode_sim
	add_payload := '{"id":"ode_plot","title":"ODE Trajectory Plot","kind":"viz_plot","kernel":"viz.line_plot","depends_on":["ode_sim"],"params":{"upstream_cell":"ode_sim","x_label":"t","y_label":"x"},"source":""}'
	add_msg := ipc.encode_message(ipc.new_message('add-1', 'studio.notebook.add_cell', add_payload))
	add_out := app.dispatch_bridge_message(add_msg, studio_window_name, app_origin)
	assert add_out.ok
	assert add_out.result.contains('"ode_plot"')

	// Update upstream ode_sim -> ode_stats and ode_plot become dirty
	upd_payload := '{"id":"ode_sim","params":{"omega":"3.2","damping":"0.12","steps":"24","t_end":"5.0"},"source":""}'
	upd_msg := ipc.encode_message(ipc.new_message('upd-1', 'studio.notebook.update_cell',
		upd_payload))
	upd_out := app.dispatch_bridge_message(upd_msg, studio_window_name, app_origin)
	assert upd_out.ok
	assert app.notebook.dirty_cells()! == ['ode_sim', 'ode_stats', 'ode_plot']

	// Incremental run executes only the 3 dirty cells and skips clean ones
	run_msg := ipc.encode_message(ipc.new_message('run-1', 'studio.notebook.run', '{"only_dirty":true}'))
	run_out := app.dispatch_bridge_message(run_msg, studio_window_name, app_origin)
	assert run_out.ok
	assert run_out.result.contains('"executed_cells":["ode_sim","ode_stats","ode_plot"]')
	assert app.notebook.dirty_cells()!.len == 0

	// Static export succeeds and contains zero executable <script> blocks (only type="application/json")
	exp_msg := ipc.encode_message(ipc.new_message('exp-1', 'studio.notebook.export_bundle',
		'{"embed_title":"Desktop Export","include_svg_previews":true}'))
	exp_out := app.dispatch_bridge_message(exp_msg, studio_window_name, app_origin)
	assert exp_out.ok
	assert exp_out.result.contains('"bundle_sha256"')
	assert exp_out.result.contains('Desktop Export')
	assert !exp_out.result.to_lower().contains('<script>')
}

fn test_sandbox_rejects_malicious_load_and_strips_precomputed_outputs() {
	storage_dir := make_temp_storage_dir('sandbox')
	defer { os.rmdir_all(storage_dir) or {} }

	mut app := new_studio_desktop_app(storage_dir: storage_dir)!

	// Reject allow_shell: true inside .vnb.json
	mut evil_nb := core.new_notebook(id: 'evil', title: 'Evil')!
	evil_nb.add_cell(core.Cell{
		id:     'c1'
		title:  'Stats'
		kind:   .vsl_stats
		kernel: 'vsl.stats_summary'
	})!
	evil_vnb := evil_nb.to_vnb_json().replace('"allow_shell": false', '"allow_shell": true')
	evil_req := json2.encode({
		'vnb_json': evil_vnb
	})
	evil_msg := ipc.encode_message(ipc.new_message('load-evil', 'studio.notebook.load',
		evil_req))
	evil_out := app.dispatch_bridge_message(evil_msg, studio_window_name, app_origin)
	assert !evil_out.ok
	assert evil_out.error_msg.contains('allow_shell')

	// Reject <script injection in cell params
	xss_add := '{"id":"xss","title":"XSS","kind":"markdown","kernel":"markdown.render","depends_on":[],"params":{},"source":"<script>alert(1)</script>"}'
	xss_msg := ipc.encode_message(ipc.new_message('add-xss', 'studio.notebook.add_cell',
		xss_add))
	xss_out := app.dispatch_bridge_message(xss_msg, studio_window_name, app_origin)
	assert !xss_out.ok
	assert xss_out.error_msg.contains('disallowed token')

	// Valid .vnb.json load strips untrusted precomputed SVG/outputs and forces cells dirty
	mut forged_nb := core.new_notebook(id: 'forged', title: 'Forged')!
	forged_nb.add_cell(core.Cell{
		id:     'm1'
		title:  'Markdown'
		kind:   .markdown
		kernel: 'markdown.render'
		source: 'Hello Studio'
	})!
	core.run_notebook(mut forged_nb, false)!
	forged_vnb := forged_nb.to_vnb_json().replace('"text": "Hello Studio"', '"text": "SPOOFED"')
	load_req := json2.encode({
		'vnb_json': forged_vnb
	})
	load_msg := ipc.encode_message(ipc.new_message('load-ok', 'studio.notebook.load',
		load_req))
	load_out := app.dispatch_bridge_message(load_msg, studio_window_name, app_origin)
	assert load_out.ok
	assert !load_out.result.contains('SPOOFED')
	assert app.notebook.cells[0].status == .dirty
}

fn test_viz_pqc_and_trace_ipc_and_workspace_storage() {
	storage_dir := make_temp_storage_dir('ws')
	defer { os.rmdir_all(storage_dir) or {} }

	mut app := new_studio_desktop_app(storage_dir: storage_dir)!

	pqc_json := '{"target":"demo-app","standard":"NIST IR 8547","summary":{"total":2,"quantum_vulnerable":1,"pqc_standardized":1,"migration_required":true},"findings":[]}'
	pqc_msg := ipc.encode_message(ipc.new_message('pqc-1', 'studio.viz.pqc', pqc_json))
	pqc_out := app.dispatch_bridge_message(pqc_msg, studio_window_name, app_origin)
	assert pqc_out.ok
	pqc_map := json2.decode[map[string]string](pqc_out.result)!
	assert pqc_map['svg'].contains('role="img"')

	trace_json := '{"trace_id":"t-1","agent_name":"studio","model":"v","eval_score":0.95,"passed":true,"spans":[{"span_id":"s1","name":"run","kind":"tool","start_ms":0,"duration_ms":12,"status":"ok","tokens":0}]}'
	tr_msg := ipc.encode_message(ipc.new_message('tr-1', 'studio.viz.trace', trace_json))
	tr_out := app.dispatch_bridge_message(tr_msg, studio_window_name, app_origin)
	assert tr_out.ok
	tr_map := json2.decode[map[string]string](tr_out.result)!
	assert tr_map['svg'].contains('role="img"')

	// Save workspace via vulpi.plugins.storage
	save_msg := ipc.encode_message(ipc.new_message('ws-1', 'studio.workspace.save', '{"name":"session-alpha"}'))
	save_out := app.dispatch_bridge_message(save_msg, studio_window_name, app_origin)
	assert save_out.ok

	// Path traversal key must be rejected
	bad_save := ipc.encode_message(ipc.new_message('ws-bad', 'studio.workspace.save',
		'{"name":"../escape"}'))
	bad_out := app.dispatch_bridge_message(bad_save, studio_window_name, app_origin)
	assert !bad_out.ok
	assert bad_out.error_msg.contains('traversal') || bad_out.error_msg.contains('separator')

	list_msg := ipc.encode_message(ipc.new_message('ws-2', 'studio.workspace.list', ''))
	list_out := app.dispatch_bridge_message(list_msg, studio_window_name, app_origin)
	assert list_out.ok
	assert list_out.result.contains('session-alpha')

	// Load into fresh app instance over the same storage_dir (proves persistence across restarts)
	mut app2 := new_studio_desktop_app(storage_dir: storage_dir)!
	load_msg := ipc.encode_message(ipc.new_message('ws-3', 'studio.workspace.load', '{"name":"session-alpha"}'))
	load_out := app2.dispatch_bridge_message(load_msg, studio_window_name, app_origin)
	assert load_out.ok
	assert app2.notebook.id == 'studio-desktop-sample'
	assert app2.notebook.cells[0].status == .dirty
}

fn test_webview_backend_config_and_headless_no_display_fail_closed() {
	storage_dir := make_temp_storage_dir('wv')
	defer { os.rmdir_all(storage_dir) or {} }

	old_display := os.getenv_opt('DISPLAY') or { '' }
	old_wayland := os.getenv_opt('WAYLAND_DISPLAY') or { '' }
	had_display := os.getenv_opt('DISPLAY') != none
	had_wayland := os.getenv_opt('WAYLAND_DISPLAY') != none
	os.setenv('DISPLAY', '', true)
	os.setenv('WAYLAND_DISPLAY', '', true)
	defer {
		if had_display {
			os.setenv('DISPLAY', old_display, true)
		} else {
			os.unsetenv('DISPLAY')
		}
		if had_wayland {
			os.setenv('WAYLAND_DISPLAY', old_wayland, true)
		} else {
			os.unsetenv('WAYLAND_DISPLAY')
		}
	}

	mut app := new_studio_desktop_app(storage_dir: storage_dir)!
	mut wb := new_studio_webview_backend(mut app, storage_dir: storage_dir, visible: false)!
	wv_cfg := wb.build_webview_config('Vlang Science Studio', default_window_width, default_window_height)
	assert wv_cfg.url == app_entry_url
	assert wv_cfg.app_id == studio_app_id
	assert !wv_cfg.allow_remote_navigation
	assert !wv_cfg.allow_insecure_http
	assert wv_cfg.csp == studio_csp
	assert wb.effective_origin(wv_cfg.url) == app_origin

	// Verify embedded asset registered on global ProtocolRegistry
	resp := webview.resolve_protocol_uri(app_entry_url)!
	assert resp.status == 200
	assert resp.headers['Content-Security-Policy'] == studio_csp

	mut rt := runtime.new_app(runtime.AppConfig{
		name:   studio_app_id
		title:  'Vlang Science Studio'
		width:  default_window_width
		height: default_window_height
	}, wb)!
	rt.run() or {
		$if linux {
			assert err is webview.NoDisplayError
			assert rt.state == .init
			return
		} $else {
			_ = err
			return
		}
	}
	$if darwin || windows {
		rt.shutdown()!
	} $else {
		assert false, 'expected NoDisplayError on headless Linux'
	}
}

fn test_studio_terminal_witty_0_0_17_probe() {
	policy := studio_terminal_policy(os.getwd(), false)
	assert policy.prefer_witty_vt
	lib_override := os.getenv('VULPI_WITTY_VT_LIB').trim_space()
	if lib_override != '' {
		info := vterm.probe_witty_vt_library() or {
			assert false, 'expected libwitty-vt at ${lib_override} to load cleanly'
			return
		}
		assert info.backend == 'libwitty-vt'
		assert info.witty_vt_available
		assert info.abi_version.starts_with('witty-vt-')
		assert info.library_path == lib_override
	}
}
