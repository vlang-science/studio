module desktop

import json2
import os
import strings
import sync
import studio.core
import studio.server
import studio.viz
import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.storage
import vulpi.runtime
import vulpi.webview

// studio_app_id is the reverse-DNS application identifier for Studio Desktop.
pub const studio_app_id = 'io.vlangscience.studio'

// studio_window_name is the capability-checked window identifier for the main Studio window.
pub const studio_window_name = 'main'

// default_window_width is the default desktop window width in pixels.
pub const default_window_width = 1280

// default_window_height is the default desktop window height in pixels.
pub const default_window_height = 840

// event_notebook_updated is emitted over `window.__vulpi__.emit` when notebook state changes.
pub const event_notebook_updated = 'studio:notebook_updated'

// DesktopConfig configures creation and launch of `StudioDesktopApp`.
@[params]
pub struct DesktopConfig {
pub:
	title         string = 'Vlang Science Studio'
	width         int    = default_window_width
	height        int    = default_window_height
	debug         bool
	visible       bool               = true
	storage_dir   string             = default_storage_dir()
	policy        core.SandboxPolicy = core.default_sandbox_policy()
	notebook      ?core.Notebook
	async_workers int
}

struct LoadNotebookPayload {
	vnb_json string
}

struct AddCellPayload {
	id         string
	title      string
	kind       string
	kernel     string
	depends_on []string
	params     map[string]string
	source     string
}

struct UpdateCellPayload {
	id     string
	params map[string]string
	source string
}

struct RunNotebookPayload {
	only_dirty bool = true
}

struct ExportBundlePayload {
	embed_title          string
	include_svg_previews bool = true
}

struct WorkspaceNamePayload {
	name string
}

// StudioDesktopApp binds `studio.core`, `studio.viz`, and `studio.server` to Vulpi's
// capability-gated IPC router, embedded `vulpi://app/` assets, and scoped workspace storage.
@[heap]
pub struct StudioDesktopApp {
pub:
	cfg         DesktopConfig
	policy      core.SandboxPolicy
	perms       capabilities.PermissionSet
	storage_dir string
pub mut:
	notebook core.Notebook
	router   ipc.Router
mut:
	mu        &sync.Mutex = sync.new_mutex()
	has_store bool
	store     storage.Store
	backend   &runtime.WebviewBackend = unsafe { nil }
}

// allowed_studio_commands returns the explicit allowlist of IPC commands granted to the Studio UI.
pub fn allowed_studio_commands() []string {
	return [
		'studio.health',
		'studio.kernels.list',
		'studio.notebook.get',
		'studio.notebook.load',
		'studio.notebook.add_cell',
		'studio.notebook.update_cell',
		'studio.notebook.run',
		'studio.notebook.export_bundle',
		'studio.viz.pqc',
		'studio.viz.trace',
		'studio.workspace.save',
		'studio.workspace.load',
		'studio.workspace.list',
	]
}

// studio_permission_set builds a deny-by-default `capabilities.PermissionSet` that permits
// only `allowed_studio_commands()` from `window: 'main'` and `origin: 'vulpi://app'`.
pub fn studio_permission_set() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	for cmd in allowed_studio_commands() {
		perms.grant(capabilities.Capability{
			window:  studio_window_name
			command: cmd
			scopes:  [app_origin]
		})
	}
	for denied in ['fs.read', 'fs.write', 'http.request', 'shell.exec', 'os.system', 'os.execute'] {
		perms.revoke(capabilities.Capability{
			window:  '*'
			command: denied
			scopes:  ['*']
		})
	}
	return perms
}

// default_storage_dir returns the OS-conventional user data directory for Studio workspaces.
pub fn default_storage_dir() string {
	mut data_root := ''
	$if macos {
		home := os.home_dir().trim_space()
		if home != '' {
			data_root = os.join_path(home, 'Library', 'Application Support')
		}
	} $else {
		data_root = os.data_dir().trim_space()
	}
	if data_root != '' {
		return os.join_path(data_root, 'vlang-science-studio')
	}
	return os.join_path(os.temp_dir(), 'vlang-science-studio')
}

// default_sample_notebook creates the default reactive multi-domain scientific notebook.
pub fn default_sample_notebook() !core.Notebook {
	mut nb := core.new_notebook(
		id:          'studio-desktop-sample'
		title:       'Vlang Science Studio — Reactive Workbench'
		description: 'Hard-sandboxed reactive DAG across VSL, VTL, VQL, and VSim'
	)!
	nb.add_cell(core.Cell{
		id:     'overview'
		title:  'Session Overview'
		kind:   .markdown
		kernel: 'markdown.render'
		source: 'Sandboxed reactive scientific notebook running inside Vulpi (zero shell, zero network, zero arbitrary codegen).'
	})!
	nb.add_cell(core.Cell{
		id:     'ode_sim'
		title:  'Damped Harmonic Oscillator (VSL RK45)'
		kind:   .vsl_ode
		kernel: 'vsl.ode_harmonic'
		params: {
			'damping': '0.18'
			'omega':   '2.4'
			'steps':   '36'
			't_end':   '6.0'
		}
	})!
	nb.add_cell(core.Cell{
		id:         'ode_stats'
		title:      'Trajectory Summary (VSL Stats)'
		kind:       .vsl_stats
		kernel:     'vsl.stats_summary'
		depends_on: ['ode_sim']
		params:     {
			'upstream_cell': 'ode_sim'
		}
	})!
	nb.add_cell(core.Cell{
		id:     'bloch_qubit'
		title:  'Single-Qubit State (VQL Bloch)'
		kind:   .vql_bloch
		kernel: 'vql.bloch_circuit'
		params: {
			'phi':   '0.52359878'
			'theta': '1.04719755'
		}
	})!
	nb.add_cell(core.Cell{
		id:     'qec_steane'
		title:  'Steane [[7,1,3]] QEC Syndrome (VQL)'
		kind:   .vql_qec
		kernel: 'vql.qec_steane'
		params: {
			'pauli': 'y'
			'qubit': '3'
		}
	})!
	core.run_notebook(mut nb, false)!
	return nb
}

// new_studio_desktop_app creates a sandbox-validated `StudioDesktopApp` with all `studio.*`
// IPC handlers registered on `router` and gated by `studio_permission_set()`.
pub fn new_studio_desktop_app(cfg DesktopConfig) !&StudioDesktopApp {
	core.validate_policy(cfg.policy)!
	if cfg.width <= 0 || cfg.height <= 0 {
		return error('desktop: window dimensions must be positive')
	}
	if cfg.title.trim_space() == '' {
		return error('desktop: window title must not be empty')
	}
	mut initial_nb := if nb := cfg.notebook {
		core.validate_policy(nb.policy)!
		nb
	} else {
		default_sample_notebook()!
	}
	initial_nb.policy = cfg.policy

	mut has_store := false
	mut store := storage.Store{}
	trimmed_dir := cfg.storage_dir.trim_space()
	if trimmed_dir != '' {
		store = storage.new_store(trimmed_dir)!
		has_store = true
	}

	mut app := &StudioDesktopApp{
		cfg:         cfg
		policy:      cfg.policy
		perms:       studio_permission_set()
		storage_dir: trimmed_dir
		notebook:    initial_nb
		router:      ipc.new_router()
		has_store:   has_store
		store:       store
	}
	app.register_handlers_on(mut app.router)
	return app
}

// dispatch_bridge_message parses, capability-checks, and dispatches one raw Vulpi bridge JSON envelope.
pub fn (mut app StudioDesktopApp) dispatch_bridge_message(raw_json string, window_name string, origin string) webview.BridgeOutcome {
	return webview.handle_bridge_message(raw_json, app.router, app.perms, window_name,
		origin)
}

// attach_to_webview_backend binds `app`'s IPC handlers onto `wb` so native WebView bridge messages
// invoke the exact same sandboxed handlers.
pub fn (mut app StudioDesktopApp) attach_to_webview_backend(mut wb runtime.WebviewBackend) ! {
	app.register_handlers_on_backend(mut wb)
	app.mu.lock()
	app.backend = unsafe { &wb }
	app.mu.unlock()
}

// new_studio_webview_backend constructs a hardened `runtime.WebviewBackend` configured with
// `vulpi://app/` embedded assets, strict CSP, `allow_remote_navigation: false`,
// deny-by-default `PermissionSet`, and all `studio.*` IPC command handlers.
pub fn new_studio_webview_backend(mut app StudioDesktopApp, cfg DesktopConfig) !&runtime.WebviewBackend {
	mut wb := runtime.new_webview_backend(runtime.WebviewBackendConfig{
		window_name:             studio_window_name
		url:                     app_entry_url
		debug:                   cfg.debug
		visible:                 cfg.visible
		origin:                  app_origin
		perms:                   app.perms
		async_workers:           cfg.async_workers
		allow_remote_navigation: false
		allow_insecure_http:     false
		csp:                     studio_csp
		app_id:                  studio_app_id
		assets:                  embedded_assets()
	})!
	app.attach_to_webview_backend(mut wb)!
	return wb
}

// run_studio_desktop creates the `StudioDesktopApp`, `WebviewBackend`, and `runtime.App`,
// opens the native desktop window, and enters the native event loop.
pub fn run_studio_desktop(cfg DesktopConfig) ! {
	mut app := new_studio_desktop_app(cfg)!
	mut wb := new_studio_webview_backend(mut app, cfg)!
	mut rt := runtime.new_app(runtime.AppConfig{
		name:   studio_app_id
		title:  cfg.title
		width:  cfg.width
		height: cfg.height
	}, wb)!
	rt.run()!
	defer {
		rt.shutdown() or {}
	}
	wb.run()!
}

// run_headless_smoke exercises the full `runtime.App` + `runtime.MockBackend` lifecycle and
// core IPC commands headlessly with zero display server required.
pub fn (mut app StudioDesktopApp) run_headless_smoke(mut backend runtime.MockBackend) !string {
	mut rt := runtime.new_app(runtime.AppConfig{
		name:   studio_app_id
		title:  app.cfg.title
		width:  app.cfg.width
		height: app.cfg.height
	}, backend)!
	rt.run()!
	health_msg := ipc.encode_message(ipc.new_message('smoke-1', 'studio.health', ''))
	health_res := app.dispatch_bridge_message(health_msg, studio_window_name, app_origin)
	if !health_res.ok {
		return error('desktop.run_headless_smoke: studio.health failed: ${health_res.error_msg}')
	}
	run_msg := ipc.encode_message(ipc.new_message('smoke-2', 'studio.notebook.run', '{"only_dirty":false}'))
	run_res := app.dispatch_bridge_message(run_msg, studio_window_name, app_origin)
	if !run_res.ok {
		return error('desktop.run_headless_smoke: studio.notebook.run failed: ${run_res.error_msg}')
	}
	export_msg := ipc.encode_message(ipc.new_message('smoke-3', 'studio.notebook.export_bundle',
		'{"include_svg_previews":true}'))
	export_res := app.dispatch_bridge_message(export_msg, studio_window_name, app_origin)
	if !export_res.ok {
		return error('desktop.run_headless_smoke: studio.notebook.export_bundle failed: ${export_res.error_msg}')
	}
	rt.shutdown()!
	return health_res.result
}

fn (mut app StudioDesktopApp) register_handlers_on(mut router ipc.Router) {
	router.register('studio.health', fn [mut app] (msg ipc.Message) !string {
		return app.handle_health(msg)
	})
	router.register('studio.kernels.list', fn [mut app] (msg ipc.Message) !string {
		return app.handle_kernels_list(msg)
	})
	router.register('studio.notebook.get', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_get(msg)
	})
	router.register('studio.notebook.load', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_load(msg)
	})
	router.register('studio.notebook.add_cell', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_add_cell(msg)
	})
	router.register('studio.notebook.update_cell', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_update_cell(msg)
	})
	router.register('studio.notebook.run', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_run(msg)
	})
	router.register('studio.notebook.export_bundle', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_export_bundle(msg)
	})
	router.register('studio.viz.pqc', fn [mut app] (msg ipc.Message) !string {
		return app.handle_viz_pqc(msg)
	})
	router.register('studio.viz.trace', fn [mut app] (msg ipc.Message) !string {
		return app.handle_viz_trace(msg)
	})
	router.register('studio.workspace.save', fn [mut app] (msg ipc.Message) !string {
		return app.handle_workspace_save(msg)
	})
	router.register('studio.workspace.load', fn [mut app] (msg ipc.Message) !string {
		return app.handle_workspace_load(msg)
	})
	router.register('studio.workspace.list', fn [mut app] (msg ipc.Message) !string {
		return app.handle_workspace_list(msg)
	})
}

fn (mut app StudioDesktopApp) register_handlers_on_backend(mut wb runtime.WebviewBackend) {
	wb.register_command('studio.health', fn [mut app] (msg ipc.Message) !string {
		return app.handle_health(msg)
	})
	wb.register_command('studio.kernels.list', fn [mut app] (msg ipc.Message) !string {
		return app.handle_kernels_list(msg)
	})
	wb.register_command('studio.notebook.get', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_get(msg)
	})
	wb.register_command('studio.notebook.load', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_load(msg)
	})
	wb.register_command('studio.notebook.add_cell', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_add_cell(msg)
	})
	wb.register_command('studio.notebook.update_cell', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_update_cell(msg)
	})
	wb.register_command('studio.notebook.run', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_run(msg)
	})
	wb.register_command('studio.notebook.export_bundle', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_export_bundle(msg)
	})
	wb.register_command('studio.viz.pqc', fn [mut app] (msg ipc.Message) !string {
		return app.handle_viz_pqc(msg)
	})
	wb.register_command('studio.viz.trace', fn [mut app] (msg ipc.Message) !string {
		return app.handle_viz_trace(msg)
	})
	wb.register_command('studio.workspace.save', fn [mut app] (msg ipc.Message) !string {
		return app.handle_workspace_save(msg)
	})
	wb.register_command('studio.workspace.load', fn [mut app] (msg ipc.Message) !string {
		return app.handle_workspace_load(msg)
	})
	wb.register_command('studio.workspace.list', fn [mut app] (msg ipc.Message) !string {
		return app.handle_workspace_list(msg)
	})
}

fn (mut app StudioDesktopApp) emit_notebook_update(vnb_json string) {
	app.mu.lock()
	mut wb := app.backend
	app.mu.unlock()
	if wb != unsafe { nil } && wb.open_count() > 0 {
		wb.emit_all(event_notebook_updated, vnb_json) or {}
	}
}

fn (mut app StudioDesktopApp) handle_health(_ ipc.Message) !string {
	kernels := core.registered_kernels()
	return '{"status":"ok","app_id":"${studio_app_id}","kernel_count":${kernels.len},"sandbox":{"allow_shell":false,"allow_network":false,"allow_arbitrary_codegen":false,"max_cells":${app.policy.max_cells},"max_output_bytes":${app.policy.max_output_bytes},"timeout_ms":${app.policy.timeout_ms}}}'
}

fn (mut app StudioDesktopApp) handle_kernels_list(_ ipc.Message) !string {
	return json2.encode(core.registered_kernels(), prettify: true)
}

fn (mut app StudioDesktopApp) handle_notebook_get(_ ipc.Message) !string {
	app.mu.lock()
	defer { app.mu.unlock() }
	return app.notebook.to_vnb_json()
}

fn (mut app StudioDesktopApp) handle_notebook_load(msg ipc.Message) !string {
	req := json2.decode[LoadNotebookPayload](msg.payload) or {
		return error('desktop.notebook.load: invalid JSON payload: ${err}')
	}
	mut loaded := core.notebook_from_vnb_json(req.vnb_json)!
	loaded.policy = app.policy
	core.validate_policy(loaded.policy)!
	vnb := loaded.to_vnb_json()
	app.mu.lock()
	app.notebook = loaded
	app.mu.unlock()
	app.emit_notebook_update(vnb)
	return '{"notebook":${vnb}}'
}

fn (mut app StudioDesktopApp) handle_notebook_add_cell(msg ipc.Message) !string {
	req := json2.decode[AddCellPayload](msg.payload) or {
		return error('desktop.notebook.add_cell: invalid JSON payload: ${err}')
	}
	kind := parse_cell_kind(req.kind, req.kernel)!
	app.mu.lock()
	app.notebook.add_cell(core.Cell{
		id:         req.id
		title:      req.title
		kind:       kind
		kernel:     req.kernel
		depends_on: req.depends_on
		params:     req.params
		source:     req.source
	}) or {
		app.mu.unlock()
		return err
	}
	vnb := app.notebook.to_vnb_json()
	app.mu.unlock()
	app.emit_notebook_update(vnb)
	return '{"notebook":${vnb}}'
}

fn (mut app StudioDesktopApp) handle_notebook_update_cell(msg ipc.Message) !string {
	req := json2.decode[UpdateCellPayload](msg.payload) or {
		return error('desktop.notebook.update_cell: invalid JSON payload: ${err}')
	}
	app.mu.lock()
	app.notebook.update_cell(req.id, req.params, req.source) or {
		app.mu.unlock()
		return err
	}
	vnb := app.notebook.to_vnb_json()
	app.mu.unlock()
	app.emit_notebook_update(vnb)
	return '{"notebook":${vnb}}'
}

fn (mut app StudioDesktopApp) handle_notebook_run(msg ipc.Message) !string {
	mut only_dirty := true
	if msg.payload.trim_space() != '' {
		req := json2.decode[RunNotebookPayload](msg.payload) or {
			return error('desktop.notebook.run: invalid JSON payload: ${err}')
		}
		only_dirty = req.only_dirty
	}
	app.mu.lock()
	app.notebook.policy = app.policy
	summary := core.run_notebook(mut app.notebook, only_dirty) or {
		app.mu.unlock()
		return err
	}
	for c in app.notebook.cells {
		if c.output.svg.len > 0 {
			server.validate_safe_svg(c.output.svg) or {
				app.mu.unlock()
				return err
			}
		}
	}
	vnb := app.notebook.to_vnb_json()
	app.mu.unlock()
	app.emit_notebook_update(vnb)
	mut sb := strings.new_builder(1024)
	sb.write_string('{"summary":')
	sb.write_string(json2.encode(summary))
	sb.write_string(',"notebook":')
	sb.write_string(vnb)
	sb.write_string('}')
	return sb.str()
}

fn (mut app StudioDesktopApp) handle_notebook_export_bundle(msg ipc.Message) !string {
	mut cfg := server.BundleExportConfig{
		include_svg_previews: true
	}
	if msg.payload.trim_space() != '' {
		req := json2.decode[ExportBundlePayload](msg.payload) or {
			return error('desktop.notebook.export_bundle: invalid JSON payload: ${err}')
		}
		cfg = server.BundleExportConfig{
			embed_title:          req.embed_title
			include_svg_previews: req.include_svg_previews
		}
	}
	app.mu.lock()
	nb := app.notebook
	app.mu.unlock()
	bundle := server.export_static_bundle(nb, cfg)!
	return json2.encode(bundle)
}

fn (mut app StudioDesktopApp) handle_viz_pqc(msg ipc.Message) !string {
	rep := viz.parse_pqc_migration_report_json(msg.payload)!
	svg := viz.render_pqc_risk_svg(rep, viz.VisualConfig{})!
	server.validate_safe_svg(svg)!
	return json2.encode({
		'svg': svg
	})
}

fn (mut app StudioDesktopApp) handle_viz_trace(msg ipc.Message) !string {
	tr := viz.parse_ai_trace_json(msg.payload)!
	svg := viz.render_ai_trace_svg(tr, viz.VisualConfig{})!
	server.validate_safe_svg(svg)!
	return json2.encode({
		'svg': svg
	})
}

fn (mut app StudioDesktopApp) handle_workspace_save(msg ipc.Message) !string {
	req := json2.decode[WorkspaceNamePayload](msg.payload) or {
		return error('desktop.workspace.save: invalid JSON payload: ${err}')
	}
	key := req.name.trim_space()
	storage.validate_key(key)!
	app.mu.lock()
	if !app.has_store {
		app.mu.unlock()
		return error('desktop.workspace.save: persistent storage is disabled')
	}
	vnb := app.notebook.to_vnb_json()
	store := app.store
	app.mu.unlock()
	store.set(key, vnb)!
	return json2.encode({
		'ok':   'true'
		'name': key
	})
}

fn (mut app StudioDesktopApp) handle_workspace_load(msg ipc.Message) !string {
	req := json2.decode[WorkspaceNamePayload](msg.payload) or {
		return error('desktop.workspace.load: invalid JSON payload: ${err}')
	}
	key := req.name.trim_space()
	storage.validate_key(key)!
	app.mu.lock()
	if !app.has_store {
		app.mu.unlock()
		return error('desktop.workspace.load: persistent storage is disabled')
	}
	store := app.store
	app.mu.unlock()
	raw := store.get(key)!
	// Always validate stored .vnb.json through SandboxPolicy and strip cached outputs.
	mut loaded := core.notebook_from_vnb_json(raw)!
	loaded.policy = app.policy
	vnb := loaded.to_vnb_json()
	app.mu.lock()
	app.notebook = loaded
	app.mu.unlock()
	app.emit_notebook_update(vnb)
	return '{"notebook":${vnb}}'
}

fn (mut app StudioDesktopApp) handle_workspace_list(_ ipc.Message) !string {
	app.mu.lock()
	if !app.has_store {
		app.mu.unlock()
		return '[]'
	}
	store := app.store
	app.mu.unlock()
	keys := store.list()!
	return json2.encode(keys)
}

fn parse_cell_kind(raw_kind string, kernel string) !core.CellKind {
	k := raw_kind.trim_space()
	if k != '' {
		return match k {
			'markdown' { .markdown }
			'vsl_stats' { .vsl_stats }
			'vsl_ode' { .vsl_ode }
			'vtl_tensor' { .vtl_tensor }
			'vql_bloch' { .vql_bloch }
			'vql_qec' { .vql_qec }
			'vdl_query' { .vdl_query }
			'vsciml_pinn' { .vsciml_pinn }
			'vsim_cartpole' { .vsim_cartpole }
			'viz_plot' { .viz_plot }
			'viz_pqc_report' { .viz_pqc_report }
			'viz_ai_trace' { .viz_ai_trace }
			else { return error('desktop: unknown cell kind `${k}`') }
		}
	}
	return match kernel.trim_space() {
		'markdown.render' { .markdown }
		'vsl.stats_summary' { .vsl_stats }
		'vsl.ode_harmonic' { .vsl_ode }
		'vtl.tensor_summary' { .vtl_tensor }
		'vql.bloch_circuit' { .vql_bloch }
		'vql.qec_steane' { .vql_qec }
		'vdl.frame_query' { .vdl_query }
		'vsciml.pinn_poisson' { .vsciml_pinn }
		'vsim.cartpole_lqr' { .vsim_cartpole }
		'viz.line_plot' { .viz_plot }
		'viz.pqc_risk' { .viz_pqc_report }
		'viz.ai_trace' { .viz_ai_trace }
		else { return error('desktop: unknown kernel `${kernel}`') }
	}
}
