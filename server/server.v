module server

import json2
import net.http
import os
import science_mcp.server as smcp_server
import science_mcp.tools as smcp_tools
import science_mcp.ui as smcp_ui
import strings
import studio.core
import studio.viz
import time

// ServerConfig configures the local-only Studio HTTP server, embedded Science-MCP, and CSRF/Origin guards.
@[params]
pub struct ServerConfig {
pub:
	host               string = '127.0.0.1'
	port               int    = 8765
	allow_non_loopback bool
	allowed_origins    []string           = ['http://127.0.0.1:8765', 'http://localhost:8765']
	policy             core.SandboxPolicy = core.default_sandbox_policy()
	max_request_bytes  int                = 262_144
	workspace_root     string
	enable_mcp         bool = true
}

// ExperimentRecord tracks one notebook or pipeline execution run for comparison in the Experiment Tracker.
pub struct ExperimentRecord {
pub:
	id             string
	notebook_id    string
	notebook_title string
	executed_count int
	skipped_count  int
	total_ms       f64
	timestamp_utc  string
	metrics_json   string
}

// StudioHandler implements `net.http.Handler` with Origin/CSRF checks, embedded `science-mcp` v0.2.0,
// and strict SandboxPolicy enforcement.
pub struct StudioHandler {
pub:
	cfg ServerConfig
pub mut:
	notebook    core.Notebook
	mcp_server  &smcp_server.ScienceMCPServer = unsafe { nil }
	experiments []ExperimentRecord
	web_assets  map[string][]u8
}

struct RunNotebookRequest {
	only_dirty     bool = true
	notebook_json  string
	update_cell_id string
	update_params  map[string]string
	update_source  string
	parallel       bool = true
}

struct AddCellRequest {
	id         string
	title      string
	kind       string
	kernel     string
	depends_on []string
	params     map[string]string
	source     string
}

struct UpdateCellRequest {
	id     string
	params map[string]string
	source string
}

struct LoadNotebookRequest {
	vnb_json string
}

struct LoadTemplateRequest {
	template_id string
}

struct McpCallRequest {
	name      string
	arguments string
}

struct IpynbImportRequest {
	ipynb_json string
}

fn is_loopback_host(host string) bool {
	h := host.trim_space().to_lower()
	return h == '127.0.0.1' || h == 'localhost' || h == '::1' || h == '[::1]'
}

// validate_server_config enforces loopback-only binding by default and valid SandboxPolicy.
pub fn validate_server_config(cfg ServerConfig) ! {
	core.validate_policy(cfg.policy)!
	if !cfg.allow_non_loopback && !is_loopback_host(cfg.host) {
		return error('server: non-loopback host `${cfg.host}` is prohibited by default (use 127.0.0.1)')
	}
	if cfg.port <= 0 || cfg.port > 65535 {
		return error('server: invalid port ${cfg.port}')
	}
	if cfg.max_request_bytes <= 0 || cfg.max_request_bytes > 4 * 1024 * 1024 {
		return error('server: max_request_bytes ${cfg.max_request_bytes} out of bounds')
	}
}

// new_studio_handler constructs a validated StudioHandler bound to `notebook` with an embedded in-process `ScienceMCPServer`.
pub fn new_studio_handler(cfg ServerConfig, notebook core.Notebook) !StudioHandler {
	validate_server_config(cfg)!
	core.validate_policy(notebook.policy)!
	mut mcp_srv := &smcp_server.ScienceMCPServer(unsafe { nil })
	if cfg.enable_mcp {
		ws_root := if cfg.workspace_root.trim_space().len > 0 {
			cfg.workspace_root
		} else {
			os.getwd()
		}
		mcp_srv = smcp_server.new_science_mcp_server(
			http_path:       '/mcp'
			allowed_origins: cfg.allowed_origins
			workspace_root:  ws_root
			enable_ui:       true
			enable_tasks:    true
			enable_skills:   true
		)!
	}
	return StudioHandler{
		cfg:         cfg
		notebook:    notebook
		mcp_server:  mcp_srv
		experiments: []ExperimentRecord{}
	}
}

// new_http_server creates a loopback-bound `net.http.Server` without starting the blocking accept loop.
pub fn new_http_server(cfg ServerConfig, notebook core.Notebook) !http.Server {
	handler := new_studio_handler(cfg, notebook)!
	return http.Server{
		addr:                 '${cfg.host}:${cfg.port}'
		handler:              handler
		show_startup_message: false
	}
}

fn security_headers(content_type string) http.Header {
	return http.new_header_from_map({
		.content_type:            content_type
		.content_security_policy: "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; frame-src 'self' blob: data:; object-src 'none'"
		.referrer_policy:         'no-referrer'
		.x_content_type_options:  'nosniff'
		.x_frame_options:         'SAMEORIGIN'
		.cache_control:           'no-store'
	})
}

fn make_response(status_code int, status_msg string, content_type string, body string) http.Response {
	return http.Response{
		http_version: '1.1'
		status_code:  status_code
		status_msg:   status_msg
		header:       security_headers(content_type)
		body:         body
	}
}

fn json_error_response(status_code int, status_msg string, err_msg string) http.Response {
	escaped := err_msg.replace('\\', '\\\\').replace('"', '\\"')
	return make_response(status_code, status_msg, 'application/json; charset=utf-8', '{"error":"${escaped}"}')
}

fn extract_host_name(host_header string) string {
	h := host_header.trim_space().to_lower()
	if h.starts_with('[') {
		if end := h.index(']') {
			return h[..end + 1]
		}
		return h
	}
	if colon := h.index(':') {
		return h[..colon]
	}
	return h
}

// validate_request_origin verifies Host loopback safety and Origin/Content-Type CSRF controls.
pub fn validate_request_origin(req http.Request, cfg ServerConfig) ! {
	if host_hdr := req.header.get(.host) {
		if !cfg.allow_non_loopback && !is_loopback_host(extract_host_name(host_hdr)) {
			return error('csrf/host: rejected non-loopback Host header `${host_hdr}`')
		}
	}
	if req.method in [.post, .put, .patch, .delete] {
		origin := req.header.get(.origin) or {
			return error('csrf: missing Origin header on state-changing ${req.method} request')
		}
		if origin !in cfg.allowed_origins {
			return error('csrf: Origin `${origin}` is not in allowed_origins')
		}
		ctype := req.header.get(.content_type) or { '' }
		if !ctype.to_lower().starts_with('application/json') {
			return error('csrf: mutating request requires Content-Type: application/json')
		}
	}
}

fn request_path(url string) string {
	if q := url.index('?') {
		return url[..q]
	}
	return url
}

// handle routes and validates a single Studio HTTP request (including embedded `/mcp` and `/.well-known/mcp/server-card.json`) without blocking.
pub fn (mut h StudioHandler) handle(req http.Request) http.Response {
	if req.data.len > h.cfg.max_request_bytes {
		return json_error_response(413, 'Payload Too Large', 'request body exceeds max_request_bytes')
	}

	path := request_path(req.url)

	// Embedded Science-MCP endpoints delegate Origin/protocol validation to vlib/mcp after Host loopback check.
	if path == '/mcp' || path == '/mcp/server-card'
		|| path == smcp_server.well_known_server_card_path {
		if host_hdr := req.header.get(.host) {
			if !h.cfg.allow_non_loopback && !is_loopback_host(extract_host_name(host_hdr)) {
				return json_error_response(403, 'Forbidden', 'csrf/host: rejected non-loopback Host header')
			}
		}
		if h.mcp_server == unsafe { nil } {
			return json_error_response(503, 'Service Unavailable', 'embedded science-mcp is disabled')
		}
		if req.method == .get && path == '/mcp/server-card' {
			return make_response(200, 'OK', 'application/json; charset=utf-8', h.mcp_server.server_card_json())
		}
		mut mcp_handler := h.mcp_server.http_handler()
		return mcp_handler.handle(req)
	}

	validate_request_origin(req, h.cfg) or {
		return json_error_response(403, 'Forbidden', err.msg())
	}

	if req.method == .get && path == '/health' {
		kernels := core.registered_kernels()
		mcp_tools := if h.mcp_server != unsafe { nil } {
			h.mcp_server.list_tool_names().len
		} else {
			0
		}
		mcp_ui := if h.mcp_server != unsafe { nil } {
			h.mcp_server.list_ui_views().len
		} else {
			0
		}
		body := '{"status":"ok","app_id":"io.vlangscience.studio","sandbox":{"allow_shell":false,"allow_network":false,"allow_arbitrary_codegen":false,"max_cells":${h.cfg.policy.max_cells},"max_output_bytes":${h.cfg.policy.max_output_bytes},"timeout_ms":${h.cfg.policy.timeout_ms}},"kernel_count":${kernels.len},"mcp_tool_count":${mcp_tools},"mcp_ui_count":${mcp_ui}}'
		return make_response(200, 'OK', 'application/json; charset=utf-8', body)
	}
	if req.method == .get && path == '/api/kernels' {
		body := json2.encode(core.registered_kernels(), prettify: true)
		return make_response(200, 'OK', 'application/json; charset=utf-8', body)
	}
	if req.method == .get && path == '/api/templates' {
		body := json2.encode(core.starter_templates(), prettify: true)
		return make_response(200, 'OK', 'application/json; charset=utf-8', body)
	}
	if req.method == .post && path == '/api/templates/load' {
		return h.handle_load_template(req)
	}
	if req.method == .get && path == '/api/notebook' {
		return make_response(200, 'OK', 'application/json; charset=utf-8', h.notebook.to_vnb_json())
	}
	if req.method == .post && path == '/api/notebook/load' {
		parsed := json2.decode[LoadNotebookRequest](req.data) or {
			return json_error_response(400, 'Bad Request', 'invalid JSON: ${err}')
		}
		mut loaded := core.notebook_from_vnb_json(parsed.vnb_json) or {
			return json_error_response(403, 'Forbidden', err.msg())
		}
		loaded.policy = h.cfg.policy
		h.notebook = loaded
		return make_response(200, 'OK', 'application/json; charset=utf-8', '{"notebook":${h.notebook.to_vnb_json()}}')
	}
	if req.method == .post && path == '/api/notebook/add-cell' {
		return h.handle_add_cell(req)
	}
	if req.method == .post && path == '/api/notebook/update-cell' {
		return h.handle_update_cell(req)
	}
	if req.method == .post && path == '/api/notebook/run' {
		return h.handle_run_notebook(req)
	}
	if req.method == .get && path == '/api/notebook/export-bundle' {
		bundle := export_static_bundle(h.notebook) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
		return make_response(200, 'OK', 'application/json; charset=utf-8', json2.encode(bundle))
	}
	if req.method == .get && path == '/api/notebook/export-report' {
		report := export_print_report_html(h.notebook) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
		return make_response(200, 'OK', 'text/html; charset=utf-8', report)
	}
	if req.method == .get && path == '/api/notebook/export-ipynb' {
		return make_response(200, 'OK', 'application/json; charset=utf-8', core.notebook_to_ipynb(h.notebook))
	}
	if req.method == .post && path == '/api/notebook/import-ipynb' {
		parsed := json2.decode[IpynbImportRequest](req.data) or {
			return json_error_response(400, 'Bad Request', 'invalid JSON: ${err}')
		}
		loaded := core.notebook_from_ipynb(parsed.ipynb_json, h.cfg.policy) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
		h.notebook = loaded
		return make_response(200, 'OK', 'application/json; charset=utf-8', '{"notebook":${h.notebook.to_vnb_json()}}')
	}
	if req.method == .get && path == '/api/pipeline' {
		pipe := core.notebook_to_pipeline(h.notebook)
		return make_response(200, 'OK', 'application/json; charset=utf-8', json2.encode(pipe,
			prettify: true
		))
	}
	if req.method == .post && path == '/api/pipeline/run' {
		mut pipe := core.pipeline_from_json(req.data) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
		exec_res := core.execute_pipeline(mut pipe, h.cfg.policy) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
		h.record_experiment(pipe.id, pipe.title, exec_res.summary, '{}')
		return make_response(200, 'OK', 'application/json; charset=utf-8', json2.encode(exec_res))
	}
	if req.method == .post && path == '/api/pipeline/to-notebook' {
		pipe := core.pipeline_from_json(req.data) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
		nb := core.pipeline_to_notebook(pipe, h.cfg.policy) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
		h.notebook = nb
		return make_response(200, 'OK', 'application/json; charset=utf-8', '{"notebook":${h.notebook.to_vnb_json()}}')
	}
	if req.method == .get && path == '/api/experiments' {
		return make_response(200, 'OK', 'application/json; charset=utf-8', json2.encode(h.experiments,
			prettify: true
		))
	}
	if req.method == .get && path == '/api/mcp/tools' {
		return h.handle_mcp_list_tools()
	}
	if req.method == .post && path == '/api/mcp/call' {
		return h.handle_mcp_call(req)
	}
	if req.method == .get && path == '/api/mcp/ui' {
		return make_response(200, 'OK', 'application/json; charset=utf-8', json2.encode(smcp_ui.default_ui_views(),
			prettify: true
		))
	}
	if req.method == .get && path.starts_with('/api/mcp/ui/') {
		slug := path.all_after('/api/mcp/ui/').trim_space()
		html_doc := smcp_ui.render_ui_view(slug) or {
			return json_error_response(404, 'Not Found', err.msg())
		}
		return make_response(200, 'OK', 'text/html; charset=utf-8', html_doc)
	}
	if req.method == .get && path == '/' {
		if idx_bytes := h.web_assets['index.html'] {
			return make_response(200, 'OK', 'text/html; charset=utf-8', idx_bytes.bytestr())
		}
		return make_response(200, 'OK', 'text/html; charset=utf-8', render_studio_shell_html(h.notebook))
	}
	if req.method == .get && path.starts_with('/assets/') {
		asset_key := path.trim_left('/')
		if data := h.web_assets[asset_key] {
			ctype := if asset_key.ends_with('.js') {
				'application/javascript; charset=utf-8'
			} else if asset_key.ends_with('.css') {
				'text/css; charset=utf-8'
			} else {
				'application/octet-stream'
			}
			return make_response(200, 'OK', ctype, data.bytestr())
		}
	}
	if req.method == .post && path == '/api/viz/pqc' {
		rep := viz.parse_pqc_migration_report_json(req.data) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
		svg := viz.render_pqc_risk_svg(rep, viz.VisualConfig{}) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
		return make_response(200, 'OK', 'image/svg+xml; charset=utf-8', svg)
	}
	if req.method == .post && path == '/api/viz/trace' {
		tr := viz.parse_ai_trace_json(req.data) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
		svg := viz.render_ai_trace_svg(tr, viz.VisualConfig{}) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
		return make_response(200, 'OK', 'image/svg+xml; charset=utf-8', svg)
	}
	return json_error_response(404, 'Not Found', 'unknown route ${req.method} ${path}')
}

fn (mut h StudioHandler) record_experiment(nb_id string, nb_title string, summary core.ExecutionSummary, metrics_json string) {
	now := time.utc()
	rec := ExperimentRecord{
		id:             'run-${now.unix_milli()}-${h.experiments.len + 1}'
		notebook_id:    nb_id
		notebook_title: nb_title
		executed_count: summary.executed_cells.len
		skipped_count:  summary.skipped_cells.len
		total_ms:       summary.total_ms
		timestamp_utc:  now.format_rfc3339()
		metrics_json:   metrics_json
	}
	h.experiments << rec
	if h.experiments.len > 200 {
		h.experiments = h.experiments[h.experiments.len - 200..].clone()
	}
}

fn (mut h StudioHandler) handle_load_template(req http.Request) http.Response {
	parsed := json2.decode[LoadTemplateRequest](req.data) or {
		return json_error_response(400, 'Bad Request', 'invalid JSON: ${err}')
	}
	for tpl in core.starter_templates() {
		if tpl.id == parsed.template_id {
			mut nb := core.pipeline_to_notebook(tpl.pipeline, h.cfg.policy) or {
				return json_error_response(400, 'Bad Request', err.msg())
			}
			summary := core.run_notebook_parallel(mut nb, only_dirty: false) or {
				return json_error_response(400, 'Bad Request', err.msg())
			}
			h.notebook = nb
			h.record_experiment(nb.id, nb.title, summary, '{}')
			return make_response(200, 'OK', 'application/json; charset=utf-8', '{"summary":${json2.encode(summary)},"notebook":${h.notebook.to_vnb_json()}}')
		}
	}
	return json_error_response(404, 'Not Found', 'unknown template `${parsed.template_id}`')
}

fn (mut h StudioHandler) handle_add_cell(req http.Request) http.Response {
	parsed := json2.decode[AddCellRequest](req.data) or {
		return json_error_response(400, 'Bad Request', 'invalid JSON: ${err}')
	}
	kind := core.cell_kind_from_string(parsed.kind, parsed.kernel) or {
		return json_error_response(400, 'Bad Request', err.msg())
	}
	h.notebook.add_cell(core.Cell{
		id:         parsed.id
		title:      parsed.title
		kind:       kind
		kernel:     parsed.kernel
		depends_on: parsed.depends_on
		params:     parsed.params
		source:     parsed.source
	}) or { return json_error_response(403, 'Forbidden', err.msg()) }
	return make_response(200, 'OK', 'application/json; charset=utf-8', '{"notebook":${h.notebook.to_vnb_json()}}')
}

fn (mut h StudioHandler) handle_update_cell(req http.Request) http.Response {
	parsed := json2.decode[UpdateCellRequest](req.data) or {
		return json_error_response(400, 'Bad Request', 'invalid JSON: ${err}')
	}
	h.notebook.update_cell(parsed.id, parsed.params, parsed.source) or {
		return json_error_response(403, 'Forbidden', err.msg())
	}
	return make_response(200, 'OK', 'application/json; charset=utf-8', '{"notebook":${h.notebook.to_vnb_json()}}')
}

fn extract_tool_ui_uri(meta_json string) string {
	if meta_json.trim_space().len == 0 {
		return ''
	}
	parsed := json2.decode[json2.Any](meta_json) or { return '' }
	mp := parsed.as_map()
	if ui_any := mp['ui'] {
		ui_mp := ui_any.as_map()
		if uri_any := ui_mp['resourceUri'] {
			return uri_any.str()
		}
	}
	return ''
}

fn (mut h StudioHandler) handle_mcp_list_tools() http.Response {
	policy := if h.mcp_server != unsafe { nil } {
		h.mcp_server.policy
	} else {
		smcp_tools.default_tool_policy(os.getwd())
	}
	descs := smcp_tools.default_tool_descriptors(policy)
	mut sb := strings.new_builder(4096)
	sb.write_u8(`[`)
	for i, d in descs {
		if i > 0 {
			sb.write_u8(`,`)
		}
		ui_uri := extract_tool_ui_uri(d.tool.meta)
		sb.write_string('{"name":${json2.encode(d.tool.name)},"title":${json2.encode(d.tool.title)},"description":${json2.encode(d.tool.description)},"ui_uri":${json2.encode(ui_uri)},"input_schema":${d.tool.input_schema}}')
	}
	sb.write_u8(`]`)
	return make_response(200, 'OK', 'application/json; charset=utf-8', sb.str())
}

fn (mut h StudioHandler) handle_mcp_call(req http.Request) http.Response {
	if h.mcp_server == unsafe { nil } {
		return json_error_response(503, 'Service Unavailable', 'embedded science-mcp is disabled')
	}
	parsed := json2.decode[McpCallRequest](req.data) or {
		return json_error_response(400, 'Bad Request', 'invalid JSON: ${err}')
	}
	if smcp_tools.is_forbidden_exec_tool(parsed.name) {
		return json_error_response(403, 'Forbidden', 'forbidden MCP tool `${parsed.name}`')
	}
	args_raw := if parsed.arguments.trim_space().len > 0 { parsed.arguments } else { '{}' }
	descs := smcp_tools.default_tool_descriptors(h.mcp_server.policy)
	for d in descs {
		if d.tool.name == parsed.name {
			res := d.handler(args_raw, h.mcp_server.policy) or {
				return json_error_response(400, 'Bad Request', err.msg())
			}
			ui_uri := extract_tool_ui_uri(d.tool.meta)
			return make_response(200, 'OK', 'application/json; charset=utf-8', '{"tool":${json2.encode(parsed.name)},"ui_uri":${json2.encode(ui_uri)},"result":${json2.encode(res)}}')
		}
	}
	return json_error_response(404, 'Not Found', 'unknown MCP tool `${parsed.name}`')
}

fn (mut h StudioHandler) handle_run_notebook(req http.Request) http.Response {
	mut only_dirty := true
	mut use_parallel := true
	if req.data.trim_space().len > 0 {
		parsed := json2.decode[RunNotebookRequest](req.data) or {
			return json_error_response(400, 'Bad Request', 'invalid JSON payload: ${err}')
		}
		only_dirty = parsed.only_dirty
		use_parallel = parsed.parallel
		if parsed.notebook_json.trim_space().len > 0 {
			loaded := core.notebook_from_vnb_json(parsed.notebook_json) or {
				return json_error_response(403, 'Forbidden', err.msg())
			}
			h.notebook = loaded
		}
		if parsed.update_cell_id.trim_space().len > 0 {
			h.notebook.update_cell(parsed.update_cell_id, parsed.update_params, parsed.update_source) or {
				return json_error_response(403, 'Forbidden', err.msg())
			}
		}
	}
	h.notebook.policy = h.cfg.policy
	summary := if use_parallel {
		core.run_notebook_parallel(mut h.notebook, only_dirty: only_dirty) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
	} else {
		core.run_notebook(mut h.notebook, only_dirty) or {
			return json_error_response(400, 'Bad Request', err.msg())
		}
	}
	h.record_experiment(h.notebook.id, h.notebook.title, summary, '{}')
	mut sb := strings.new_builder(1024)
	sb.writeln('{')
	sb.writeln('  "summary": ${json2.encode(summary)},')
	sb.writeln('  "notebook": ${h.notebook.to_vnb_json()}')
	sb.write_string('}')
	return make_response(200, 'OK', 'application/json; charset=utf-8', sb.str())
}

fn render_studio_shell_html(nb core.Notebook) string {
	return '<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>${viz.escape_xml(nb.title)}</title></head><body><main><h1>${viz.escape_xml(nb.title)}</h1><p>Localhost sandboxed Vlang Science Studio (${nb.cells.len} cells, embedded Science-MCP v0.2.0).</p></main></body></html>'
}
