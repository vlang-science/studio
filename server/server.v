module server

import json2
import net.http
import strings
import studio.core
import studio.viz

// ServerConfig configures the local-only Studio HTTP server and CSRF/Origin guards.
@[params]
pub struct ServerConfig {
pub:
	host               string = '127.0.0.1'
	port               int    = 8765
	allow_non_loopback bool
	allowed_origins    []string           = ['http://127.0.0.1:8765', 'http://localhost:8765']
	policy             core.SandboxPolicy = core.default_sandbox_policy()
	max_request_bytes  int                = 262_144
}

// StudioHandler implements `net.http.Handler` with Origin/CSRF checks and strict SandboxPolicy enforcement.
pub struct StudioHandler {
pub:
	cfg ServerConfig
pub mut:
	notebook core.Notebook
}

struct RunNotebookRequest {
	only_dirty     bool = true
	notebook_json  string
	update_cell_id string
	update_params  map[string]string
	update_source  string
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

// new_studio_handler constructs a validated StudioHandler bound to `notebook`.
pub fn new_studio_handler(cfg ServerConfig, notebook core.Notebook) !StudioHandler {
	validate_server_config(cfg)!
	core.validate_policy(notebook.policy)!
	return StudioHandler{
		cfg:      cfg
		notebook: notebook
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
		.content_security_policy: "default-src 'none'; style-src 'unsafe-inline'; img-src 'self' data:"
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

// handle routes and validates a single Studio HTTP request without blocking.
pub fn (mut h StudioHandler) handle(req http.Request) http.Response {
	if req.data.len > h.cfg.max_request_bytes {
		return json_error_response(413, 'Payload Too Large', 'request body exceeds max_request_bytes')
	}
	validate_request_origin(req, h.cfg) or {
		return json_error_response(403, 'Forbidden', err.msg())
	}

	path := request_path(req.url)
	if req.method == .get && path == '/health' {
		kernels := core.registered_kernels()
		body := '{"status":"ok","sandbox":{"allow_shell":false,"allow_network":false,"allow_arbitrary_codegen":false,"max_cells":${h.cfg.policy.max_cells}},"kernel_count":${kernels.len}}'
		return make_response(200, 'OK', 'application/json; charset=utf-8', body)
	}
	if req.method == .get && path == '/api/kernels' {
		body := json2.encode(core.registered_kernels(), prettify: true)
		return make_response(200, 'OK', 'application/json; charset=utf-8', body)
	}
	if req.method == .get && path == '/api/notebook' {
		return make_response(200, 'OK', 'application/json; charset=utf-8', h.notebook.to_vnb_json())
	}
	if req.method == .get && path == '/' {
		return make_response(200, 'OK', 'text/html; charset=utf-8', render_studio_shell_html(h.notebook))
	}
	if req.method == .post && path == '/api/notebook/run' {
		return h.handle_run_notebook(req)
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

fn (mut h StudioHandler) handle_run_notebook(req http.Request) http.Response {
	mut only_dirty := true
	if req.data.trim_space().len > 0 {
		parsed := json2.decode[RunNotebookRequest](req.data) or {
			return json_error_response(400, 'Bad Request', 'invalid JSON payload: ${err}')
		}
		only_dirty = parsed.only_dirty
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
	summary := core.run_notebook(mut h.notebook, only_dirty) or {
		return json_error_response(400, 'Bad Request', err.msg())
	}
	mut sb := strings.new_builder(1024)
	sb.writeln('{')
	sb.writeln('  "summary": ${json2.encode(summary)},')
	sb.writeln('  "notebook": ${h.notebook.to_vnb_json()}')
	sb.write_string('}')
	return make_response(200, 'OK', 'application/json; charset=utf-8', sb.str())
}

fn render_studio_shell_html(nb core.Notebook) string {
	return '<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>${viz.escape_xml(nb.title)}</title></head><body><main><h1>${viz.escape_xml(nb.title)}</h1><p>Localhost sandboxed Vlang Science Studio (${nb.cells.len} cells).</p></main></body></html>'
}
