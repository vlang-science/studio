module desktop

import json2
import os
import science_mcp.server as smcp_server
import science_mcp.tools as smcp_tools
import science_mcp.ui as smcp_ui
import strings
import sync
import studio.core
import studio.server
import studio.viz
import vulpi.capabilities
import vulpi.ipc
import vulpi.plugins.confinement
import vulpi.plugins.deep_link
import vulpi.plugins.i18n
import vulpi.plugins.osinfo
import vulpi.plugins.power
import vulpi.plugins.storage
import vulpi.plugins.terminal as vterm
import vulpi.runtime
import vulpi.webview

// studio_app_id is the reverse-DNS application identifier for Studio Desktop.
pub const studio_app_id = 'io.vlangscience.studio'

// studio_window_name is the capability-checked window identifier for the main Studio window.
pub const studio_window_name = 'main'

// default_window_width is the default desktop window width in pixels.
pub const default_window_width = 1440

// default_window_height is the default desktop window height in pixels.
pub const default_window_height = 920

// event_notebook_updated is emitted over `window.__vulpi__.emit` when notebook state changes.
pub const event_notebook_updated = 'studio:notebook_updated'

// event_run_progress is emitted when reactive parallel DAG cells emit progress updates.
pub const event_run_progress = 'studio:run_progress'

// DesktopConfig configures creation and launch of `StudioDesktopApp`.
@[params]
pub struct DesktopConfig {
pub:
	title                string = 'Vlang Science Studio'
	width                int    = default_window_width
	height               int    = default_window_height
	debug                bool
	visible              bool   = true
	storage_dir          string = default_storage_dir()
	workspace_root       string
	policy               core.SandboxPolicy = core.default_sandbox_policy()
	notebook             ?core.Notebook
	async_workers        int
	allow_terminal_shell bool
	enable_mcp           bool = true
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
	parallel   bool = true
}

struct ExportBundlePayload {
	embed_title          string
	include_svg_previews bool = true
}

struct WorkspaceNamePayload {
	name string
}

struct LoadTemplatePayload {
	template_id string
}

struct McpCallPayload {
	name      string
	arguments string
}

struct McpReadUiPayload {
	slug string
}

struct IpynbImportPayload {
	ipynb_json string
}

struct CrdtApplyPayload {
	cell_id  string
	actor_id string
	index    int
	insert   string
	delete   int
}

struct RecordExperimentPayload {
	notebook_id    string
	notebook_title string
	executed_count int
	skipped_count  int
	total_ms       f64
	metrics_json   string
}

struct SqlCommandPayload {
	db        string = 'studio'
	statement string
	params    string = '[]'
}

struct StorageKeyPayload {
	key   string
	value string
}

// StudioDesktopApp binds `studio.core`, `studio.viz`, `studio.server`, `science-mcp` v0.2.0,
// and Vulpi v0.25.0 native desktop plugins to a deny-by-default multi-window IPC router.
@[heap]
pub struct StudioDesktopApp {
pub:
	cfg         DesktopConfig
	policy      core.SandboxPolicy
	perms       capabilities.PermissionSet
	storage_dir string
pub mut:
	notebook     core.Notebook
	router       ipc.Router
	mcp_server   &smcp_server.ScienceMCPServer = unsafe { nil }
	experiments  &ExperimentTracker            = unsafe { nil }
	terminal_mgr &vterm.TerminalManager        = unsafe { nil }
	deep_links   &deep_link.Manager            = unsafe { nil }
	grants       &capabilities.GrantRegistry   = capabilities.new_grant_registry()
	assets       &webview.AssetRegistry        = webview.new_asset_registry()
	binary_store ipc.BinaryStore
mut:
	mu           &sync.Mutex = sync.new_mutex()
	has_store    bool
	store        storage.Store
	crdt_buffers map[string]core.CellTextBuffer
	backend      &runtime.WebviewBackend = unsafe { nil }
}

// allowed_studio_commands returns the explicit allowlist of Studio domain IPC commands granted to `main`.
pub fn allowed_studio_commands() []string {
	return [
		'studio.health',
		'studio.kernels.list',
		'studio.templates.list',
		'studio.templates.load',
		'studio.notebook.get',
		'studio.notebook.load',
		'studio.notebook.add_cell',
		'studio.notebook.update_cell',
		'studio.notebook.run',
		'studio.notebook.export_bundle',
		'studio.notebook.export_report',
		'studio.notebook.export_ipynb',
		'studio.notebook.import_ipynb',
		'studio.pipeline.get',
		'studio.pipeline.validate',
		'studio.pipeline.run',
		'studio.pipeline.to_notebook',
		'studio.experiments.list',
		'studio.experiments.record',
		'studio.experiments.clear',
		'studio.mcp.list_tools',
		'studio.mcp.call_tool',
		'studio.mcp.list_ui',
		'studio.mcp.read_ui',
		'studio.mcp.server_card',
		'studio.crdt.apply',
		'studio.security.status',
		'studio.viz.pqc',
		'studio.viz.trace',
		'studio.workspace.save',
		'studio.workspace.load',
		'studio.workspace.list',
	]
}

// allowed_vulpi_plugin_commands returns the explicit allowlist of Vulpi v0.25.0 native plugin commands granted to `main`.
pub fn allowed_vulpi_plugin_commands() []string {
	return [
		'grant.list',
		'sql.query',
		'sql.execute',
		'sql.list_statements',
		'sql.migrations',
		'storage.get',
		'storage.set',
		'storage.delete',
		'storage.has',
		'storage.list',
		'deep_link.schemes',
		'os.info',
		'power.status',
		'i18n.locale',
		'confinement.capabilities',
		'terminal.engine_info',
		'terminal.list',
		'menu.spec',
	]
}

// allowed_inspector_commands returns the read-only command allowlist granted to detached `inspector` windows.
pub fn allowed_inspector_commands() []string {
	return [
		'studio.health',
		'studio.notebook.get',
		'studio.pipeline.get',
		'studio.viz.pqc',
		'studio.viz.trace',
	]
}

// allowed_mcp_app_commands returns the zero-native-plugin command allowlist granted to `mcp-app` sandboxes.
pub fn allowed_mcp_app_commands() []string {
	return [
		'studio.mcp.list_tools',
		'studio.mcp.call_tool',
		'studio.mcp.read_ui',
	]
}

// studio_permission_set builds a deny-by-default multi-window `capabilities.PermissionSet` isolating
// `main`, `inspector` (read-only), and `mcp-app` (zero native plugins) on `origin: 'vulpi://app'`.
pub fn studio_permission_set() capabilities.PermissionSet {
	mut perms := capabilities.new_permission_set()
	for cmd in allowed_studio_commands() {
		perms.grant(capabilities.Capability{
			window:  studio_window_name
			command: cmd
			scopes:  [app_origin]
		})
	}
	for cmd in allowed_vulpi_plugin_commands() {
		perms.grant(capabilities.Capability{
			window:  studio_window_name
			command: cmd
			scopes:  [app_origin]
		})
	}
	for cmd in allowed_inspector_commands() {
		perms.grant(capabilities.Capability{
			window:  inspector_window_name
			command: cmd
			scopes:  [app_origin]
		})
	}
	for cmd in allowed_mcp_app_commands() {
		perms.grant(capabilities.Capability{
			window:  mcp_app_window_name
			command: cmd
			scopes:  [app_origin]
		})
	}
	for denied in ['fs.read', 'fs.write', 'http.request', 'http.get', 'shell.exec', 'sidecar.run',
		'os.system', 'os.execute'] {
		perms.revoke(capabilities.Capability{
			window:  '*'
			command: denied
			scopes:  ['*']
		})
	}
	for native_cmd in ['terminal.spawn', 'terminal.engine_info', 'sql.execute', 'sql.query',
		'dialog.open', 'store.set', 'storage.set', 'secure_storage.get', 'clipboard.read_text',
		'menu.set', 'tray.create'] {
		perms.revoke(capabilities.Capability{
			window:  mcp_app_window_name
			command: native_cmd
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
		title:       'Vlang Science Studio - Reactive Workbench'
		description: 'Hard-sandboxed parallel reactive DAG across VSL, VTL, VQL, VPQC, VSim, and Science-MCP'
	)!
	nb.add_cell(core.Cell{
		id:     'overview'
		title:  'Session Overview'
		kind:   .markdown
		kernel: 'markdown.render'
		source: 'Sandboxed reactive scientific notebook running inside Vulpi v0.25.0 with embedded Science-MCP v0.2.0 (zero shell, zero network, zero arbitrary codegen inside cells).'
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
	core.run_notebook_parallel(mut nb, only_dirty: false)!
	return nb
}

// new_studio_desktop_app creates a sandbox-validated `StudioDesktopApp` wiring all Studio IPC handlers,
// embedded `science-mcp` v0.2.0, SQLite `ExperimentTracker`, and Vulpi v0.25.0 native desktop plugins.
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

	ws_root := if cfg.workspace_root.trim_space() != '' {
		cfg.workspace_root.trim_space()
	} else {
		os.getwd()
	}
	mut mcp_srv := &smcp_server.ScienceMCPServer(unsafe { nil })
	if cfg.enable_mcp {
		mcp_srv = smcp_server.new_science_mcp_server(
			http_path:      '/mcp'
			workspace_root: ws_root
			enable_ui:      true
			enable_tasks:   true
			enable_skills:  true
		)!
	}

	mut exp_tracker := new_experiment_tracker(trimmed_dir)!
	mut term_mgr := vterm.new_terminal_manager(studio_terminal_policy(ws_root, cfg.allow_terminal_shell))
	mut dl_mgr := deep_link.new_manager([
		deep_link.SchemeRule{
			scheme: studio_deep_link_scheme
		},
	])!
	mut grants := capabilities.new_grant_registry()
	mut assets := webview.new_asset_registry()
	assets.attach_grants(grants, true)
	bin_store := ipc.new_binary_store(64 * 1024 * 1024)

	mut app := &StudioDesktopApp{
		cfg:          cfg
		policy:       cfg.policy
		perms:        studio_permission_set()
		storage_dir:  trimmed_dir
		notebook:     initial_nb
		router:       ipc.new_router()
		mcp_server:   mcp_srv
		experiments:  exp_tracker
		terminal_mgr: term_mgr
		deep_links:   dl_mgr
		grants:       grants
		assets:       assets
		binary_store: bin_store
		has_store:    has_store
		store:        store
		crdt_buffers: map[string]core.CellTextBuffer{}
	}
	app.register_handlers_on(mut app.router)
	return app
}

// dispatch_bridge_message parses, capability-checks, and dispatches one raw Vulpi bridge JSON envelope.
pub fn (mut app StudioDesktopApp) dispatch_bridge_message(raw_json string, window_name string, origin string) webview.BridgeOutcome {
	return webview.handle_bridge_message(raw_json, app.router, app.perms, window_name,
		origin)
}

// attach_to_webview_backend binds `app`'s Studio + Vulpi v0.25.0 plugin IPC handlers onto `wb`.
pub fn (mut app StudioDesktopApp) attach_to_webview_backend(mut wb runtime.WebviewBackend) ! {
	mut r := wb.router()
	app.register_handlers_on(mut r)
	app.mu.lock()
	app.backend = unsafe { &wb }
	app.mu.unlock()
}

// new_studio_webview_backend constructs a hardened Vulpi v0.25.0 `runtime.WebviewBackend` with
// `vulpi://app/` embedded assets, strict CSP, `require_sandbox: true`, `freeze_prototype: true`,
// `bridge_main_frame_only: true`, `drag_drop_enabled: true`, `url_schemes: ['vlang-studio']`,
// deny-by-default multi-window `PermissionSet`, and all Studio + Vulpi IPC handlers.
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
		app_name:                cfg.title
		assets:                  embedded_assets()
		drag_drop_enabled:       true
		require_sandbox:         true
		freeze_prototype:        true
		bridge_main_frame_only:  true
		url_schemes:             [studio_deep_link_scheme]
	})!
	app.attach_to_webview_backend(mut wb)!
	return wb
}

// run_studio_desktop creates the `StudioDesktopApp`, configures sanitized crash hooks,
// creates the hardened `WebviewBackend` and `runtime.App`, and enters the native event loop.
pub fn run_studio_desktop(cfg DesktopConfig) ! {
	mut app := new_studio_desktop_app(cfg)!
	defer {
		if app.terminal_mgr != unsafe { nil } {
			app.terminal_mgr.shutdown()
		}
		if app.experiments != unsafe { nil } {
			app.experiments.close()
		}
	}
	if cfg.storage_dir.trim_space() != '' {
		runtime.configure_crash_hook(runtime.CrashHookConfig{
			crash_dir: os.join_path(cfg.storage_dir, 'crashes')
		}) or {}
	}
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
// core Studio + Science-MCP + Vulpi plugin IPC commands headlessly with zero display server required.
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
	run_msg := ipc.encode_message(ipc.new_message('smoke-2', 'studio.notebook.run', '{"only_dirty":false,"parallel":true}'))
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
	mcp_msg := ipc.encode_message(ipc.new_message('smoke-4', 'studio.mcp.list_tools', ''))
	mcp_res := app.dispatch_bridge_message(mcp_msg, studio_window_name, app_origin)
	if !mcp_res.ok {
		return error('desktop.run_headless_smoke: studio.mcp.list_tools failed: ${mcp_res.error_msg}')
	}
	rt.shutdown()!
	return health_res.result
}

fn (mut app StudioDesktopApp) register_handlers_on(mut router ipc.Router) {
	// Studio Workbench commands
	router.register('studio.health', fn [mut app] (msg ipc.Message) !string {
		return app.handle_health(msg)
	})
	router.register('studio.kernels.list', fn [mut app] (msg ipc.Message) !string {
		return app.handle_kernels_list(msg)
	})
	router.register('studio.templates.list', fn [mut app] (msg ipc.Message) !string {
		return app.handle_templates_list(msg)
	})
	router.register('studio.templates.load', fn [mut app] (msg ipc.Message) !string {
		return app.handle_templates_load(msg)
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
	router.register('studio.notebook.export_report', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_export_report(msg)
	})
	router.register('studio.notebook.export_ipynb', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_export_ipynb(msg)
	})
	router.register('studio.notebook.import_ipynb', fn [mut app] (msg ipc.Message) !string {
		return app.handle_notebook_import_ipynb(msg)
	})
	router.register('studio.pipeline.get', fn [mut app] (msg ipc.Message) !string {
		return app.handle_pipeline_get(msg)
	})
	router.register('studio.pipeline.validate', fn [mut app] (msg ipc.Message) !string {
		return app.handle_pipeline_validate(msg)
	})
	router.register('studio.pipeline.run', fn [mut app] (msg ipc.Message) !string {
		return app.handle_pipeline_run(msg)
	})
	router.register('studio.pipeline.to_notebook', fn [mut app] (msg ipc.Message) !string {
		return app.handle_pipeline_to_notebook(msg)
	})
	router.register('studio.experiments.list', fn [mut app] (msg ipc.Message) !string {
		return app.handle_experiments_list(msg)
	})
	router.register('studio.experiments.record', fn [mut app] (msg ipc.Message) !string {
		return app.handle_experiments_record(msg)
	})
	router.register('studio.experiments.clear', fn [mut app] (msg ipc.Message) !string {
		return app.handle_experiments_clear(msg)
	})
	router.register('studio.mcp.list_tools', fn [mut app] (msg ipc.Message) !string {
		return app.handle_mcp_list_tools(msg)
	})
	router.register('studio.mcp.call_tool', fn [mut app] (msg ipc.Message) !string {
		return app.handle_mcp_call_tool(msg)
	})
	router.register('studio.mcp.list_ui', fn [mut app] (msg ipc.Message) !string {
		return app.handle_mcp_list_ui(msg)
	})
	router.register('studio.mcp.read_ui', fn [mut app] (msg ipc.Message) !string {
		return app.handle_mcp_read_ui(msg)
	})
	router.register('studio.mcp.server_card', fn [mut app] (msg ipc.Message) !string {
		return app.handle_mcp_server_card(msg)
	})
	router.register('studio.crdt.apply', fn [mut app] (msg ipc.Message) !string {
		return app.handle_crdt_apply(msg)
	})
	router.register('studio.security.status', fn [mut app] (msg ipc.Message) !string {
		return app.handle_security_status(msg)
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

	// Lean direct Vulpi v0.25.0 native plugin commands
	router.register('os.info', fn (_ ipc.Message) !string {
		return json2.encode(osinfo.info())
	})
	router.register('power.status', fn (_ ipc.Message) !string {
		return json2.encode(power.info())
	})
	router.register('i18n.locale', fn (_ ipc.Message) !string {
		loc := i18n.detect_locale()
		return json2.encode({
			'locale':   loc.locale_name()
			'timezone': i18n.timezone_name()
		})
	})
	router.register('confinement.capabilities', fn (_ ipc.Message) !string {
		return json2.encode(confinement.capabilities())
	})
	router.register('terminal.engine_info', fn (_ ipc.Message) !string {
		return json2.encode(vterm.active_engine_info(true))
	})
	router.register('terminal.list', fn [mut app] (_ ipc.Message) !string {
		if app.terminal_mgr == unsafe { nil } {
			return '[]'
		}
		return json2.encode(app.terminal_mgr.list(studio_window_name))
	})
	router.register('deep_link.schemes', fn (_ ipc.Message) !string {
		return json2.encode([studio_deep_link_scheme])
	})
	router.register('menu.spec', fn (_ ipc.Message) !string {
		return studio_native_menu_json()
	})
	router.register('grant.list', fn [mut app] (_ ipc.Message) !string {
		return json2.encode(app.grants.list())
	})
	router.register('sql.list_statements', fn [mut app] (msg ipc.Message) !string {
		req := json2.decode[SqlCommandPayload](msg.payload) or { SqlCommandPayload{} }
		if app.experiments == unsafe { nil } {
			return '[]'
		}
		return app.experiments.list_statements_json(req.db, studio_window_name)
	})
	router.register('sql.migrations', fn [mut app] (msg ipc.Message) !string {
		req := json2.decode[SqlCommandPayload](msg.payload) or { SqlCommandPayload{} }
		if app.experiments == unsafe { nil } {
			return '[]'
		}
		return app.experiments.applied_migrations_json(req.db, studio_window_name)
	})
	router.register('sql.query', fn [mut app] (msg ipc.Message) !string {
		req := json2.decode[SqlCommandPayload](msg.payload)!
		if app.experiments == unsafe { nil } {
			return error('desktop.sql.query: tracker unavailable')
		}
		return app.experiments.run_named_query(req.db, req.statement, studio_window_name,
			req.params)
	})
	router.register('sql.execute', fn [mut app] (msg ipc.Message) !string {
		req := json2.decode[SqlCommandPayload](msg.payload)!
		if app.experiments == unsafe { nil } {
			return error('desktop.sql.execute: tracker unavailable')
		}
		return app.experiments.run_named_execute(req.db, req.statement, studio_window_name,
			req.params)
	})
	router.register('storage.get', fn [mut app] (msg ipc.Message) !string {
		req := json2.decode[StorageKeyPayload](msg.payload)!
		storage.validate_key(req.key)!
		if !app.has_store {
			return error('desktop.storage: persistent storage disabled')
		}
		return app.store.get(req.key)
	})
	router.register('storage.set', fn [mut app] (msg ipc.Message) !string {
		req := json2.decode[StorageKeyPayload](msg.payload)!
		storage.validate_key(req.key)!
		if !app.has_store {
			return error('desktop.storage: persistent storage disabled')
		}
		app.store.set(req.key, req.value)!
		return '{"ok":true}'
	})
	router.register('storage.delete', fn [mut app] (msg ipc.Message) !string {
		req := json2.decode[StorageKeyPayload](msg.payload)!
		storage.validate_key(req.key)!
		if !app.has_store {
			return error('desktop.storage: persistent storage disabled')
		}
		app.store.delete(req.key)!
		return '{"ok":true}'
	})
	router.register('storage.has', fn [mut app] (msg ipc.Message) !string {
		req := json2.decode[StorageKeyPayload](msg.payload)!
		storage.validate_key(req.key)!
		if !app.has_store {
			return 'false'
		}
		return if app.store.has(req.key) { 'true' } else { 'false' }
	})
	router.register('storage.list', fn [mut app] (_ ipc.Message) !string {
		if !app.has_store {
			return '[]'
		}
		return json2.encode(app.store.list()!)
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
	mcp_tools := if app.mcp_server != unsafe { nil } {
		app.mcp_server.list_tool_names().len
	} else {
		0
	}
	mcp_ui := if app.mcp_server != unsafe { nil } {
		app.mcp_server.list_ui_views().len
	} else {
		0
	}
	sql_ok := app.experiments != unsafe { nil } && app.experiments.sql_enabled
	return '{"status":"ok","version":"0.3.0","app_id":"${studio_app_id}","vulpi_version":"0.25.0","kernel_count":${kernels.len},"mcp_tool_count":${mcp_tools},"mcp_ui_count":${mcp_ui},"template_count":${core.starter_templates().len},"sql_enabled":${sql_ok},"wired_plugins":${json2.encode(studio_wired_vulpi_plugins())},"sandbox":{"allow_shell":false,"allow_network":false,"allow_arbitrary_codegen":false,"max_cells":${app.policy.max_cells},"max_output_bytes":${app.policy.max_output_bytes},"timeout_ms":${app.policy.timeout_ms}}}'
}

fn (mut app StudioDesktopApp) handle_kernels_list(_ ipc.Message) !string {
	return json2.encode(core.registered_kernels(), prettify: true)
}

fn (mut app StudioDesktopApp) handle_templates_list(_ ipc.Message) !string {
	return json2.encode(core.starter_templates(), prettify: true)
}

fn (mut app StudioDesktopApp) handle_templates_load(msg ipc.Message) !string {
	req := json2.decode[LoadTemplatePayload](msg.payload) or {
		return error('desktop.templates.load: invalid JSON payload: ${err}')
	}
	for tpl in core.starter_templates() {
		if tpl.id == req.template_id {
			mut nb := core.pipeline_to_notebook(tpl.pipeline, app.policy)!
			summary := core.run_notebook_parallel(mut nb, only_dirty: false)!
			vnb := nb.to_vnb_json()
			app.mu.lock()
			app.notebook = nb
			app.mu.unlock()
			if app.experiments != unsafe { nil } {
				app.experiments.record_run(nb.id, nb.title, summary.executed_cells.len,
					summary.skipped_cells.len, summary.total_ms, '{"template":"${tpl.id}"}')
			}
			app.emit_notebook_update(vnb)
			return '{"summary":${json2.encode(summary)},"notebook":${vnb}}'
		}
	}
	return error('desktop.templates.load: unknown template `${req.template_id}`')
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
	kind := core.cell_kind_from_string(req.kind, req.kernel)!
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
	mut use_parallel := true
	if msg.payload.trim_space() != '' {
		req := json2.decode[RunNotebookPayload](msg.payload) or {
			return error('desktop.notebook.run: invalid JSON payload: ${err}')
		}
		only_dirty = req.only_dirty
		use_parallel = req.parallel
	}
	app.mu.lock()
	app.notebook.policy = app.policy
	summary := if use_parallel {
		core.run_notebook_parallel(mut app.notebook, only_dirty: only_dirty) or {
			app.mu.unlock()
			return err
		}
	} else {
		core.run_notebook(mut app.notebook, only_dirty) or {
			app.mu.unlock()
			return err
		}
	}
	for c in app.notebook.cells {
		if c.output.svg.len > 0 {
			server.validate_safe_svg(c.output.svg) or {
				app.mu.unlock()
				return err
			}
		}
	}
	nb_id := app.notebook.id
	nb_title := app.notebook.title
	vnb := app.notebook.to_vnb_json()
	app.mu.unlock()
	if app.experiments != unsafe { nil } {
		app.experiments.record_run(nb_id, nb_title, summary.executed_cells.len,
			summary.skipped_cells.len, summary.total_ms, '{}')
	}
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

fn (mut app StudioDesktopApp) handle_notebook_export_report(msg ipc.Message) !string {
	mut cfg := server.BundleExportConfig{
		include_svg_previews: true
	}
	if msg.payload.trim_space() != '' {
		req := json2.decode[ExportBundlePayload](msg.payload) or {
			return error('desktop.notebook.export_report: invalid JSON payload: ${err}')
		}
		cfg = server.BundleExportConfig{
			embed_title:          req.embed_title
			include_svg_previews: req.include_svg_previews
		}
	}
	app.mu.lock()
	nb := app.notebook
	app.mu.unlock()
	html_doc := server.export_print_report_html(nb, cfg)!
	return json2.encode({
		'html': html_doc
	})
}

fn (mut app StudioDesktopApp) handle_notebook_export_ipynb(_ ipc.Message) !string {
	app.mu.lock()
	nb := app.notebook
	app.mu.unlock()
	return core.notebook_to_ipynb(nb)
}

fn (mut app StudioDesktopApp) handle_notebook_import_ipynb(msg ipc.Message) !string {
	req := json2.decode[IpynbImportPayload](msg.payload) or {
		return error('desktop.notebook.import_ipynb: invalid JSON payload: ${err}')
	}
	loaded := core.notebook_from_ipynb(req.ipynb_json, app.policy)!
	vnb := loaded.to_vnb_json()
	app.mu.lock()
	app.notebook = loaded
	app.mu.unlock()
	app.emit_notebook_update(vnb)
	return '{"notebook":${vnb}}'
}

fn (mut app StudioDesktopApp) handle_pipeline_get(_ ipc.Message) !string {
	app.mu.lock()
	nb := app.notebook
	app.mu.unlock()
	pipe := core.notebook_to_pipeline(nb)
	return json2.encode(pipe, prettify: true)
}

fn (mut app StudioDesktopApp) handle_pipeline_validate(msg ipc.Message) !string {
	pipe := core.pipeline_from_json(msg.payload)!
	order := core.validate_pipeline(pipe, app.policy)!
	return json2.encode({
		'valid': 'true'
		'order': order.join(',')
	})
}

fn (mut app StudioDesktopApp) handle_pipeline_run(msg ipc.Message) !string {
	mut pipe := core.pipeline_from_json(msg.payload)!
	res := core.execute_pipeline(mut pipe, app.policy)!
	if app.experiments != unsafe { nil } {
		app.experiments.record_run(pipe.id, pipe.title, res.summary.executed_cells.len,
			res.summary.skipped_cells.len, res.summary.total_ms, '{"mode":"pipeline"}')
	}
	return json2.encode(res)
}

fn (mut app StudioDesktopApp) handle_pipeline_to_notebook(msg ipc.Message) !string {
	pipe := core.pipeline_from_json(msg.payload)!
	nb := core.pipeline_to_notebook(pipe, app.policy)!
	vnb := nb.to_vnb_json()
	app.mu.lock()
	app.notebook = nb
	app.mu.unlock()
	app.emit_notebook_update(vnb)
	return '{"notebook":${vnb}}'
}

fn (mut app StudioDesktopApp) handle_experiments_list(_ ipc.Message) !string {
	if app.experiments == unsafe { nil } {
		return '[]'
	}
	return json2.encode(app.experiments.list_runs(), prettify: true)
}

fn (mut app StudioDesktopApp) handle_experiments_record(msg ipc.Message) !string {
	if app.experiments == unsafe { nil } {
		return error('desktop.experiments.record: tracker unavailable')
	}
	req := json2.decode[RecordExperimentPayload](msg.payload) or {
		return error('desktop.experiments.record: invalid JSON: ${err}')
	}
	run := app.experiments.record_run(req.notebook_id, req.notebook_title, req.executed_count,
		req.skipped_count, req.total_ms, req.metrics_json)
	return json2.encode(run)
}

fn (mut app StudioDesktopApp) handle_experiments_clear(_ ipc.Message) !string {
	if app.experiments != unsafe { nil } {
		app.experiments.clear_runs()
	}
	return '{"ok":true}'
}

fn extract_mcp_ui_uri(meta_json string) string {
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

fn (mut app StudioDesktopApp) handle_mcp_list_tools(_ ipc.Message) !string {
	policy := if app.mcp_server != unsafe { nil } {
		app.mcp_server.policy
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
		ui_uri := extract_mcp_ui_uri(d.tool.meta)
		sb.write_string('{"name":${json2.encode(d.tool.name)},"title":${json2.encode(d.tool.title)},"description":${json2.encode(d.tool.description)},"ui_uri":${json2.encode(ui_uri)},"input_schema":${d.tool.input_schema}}')
	}
	sb.write_u8(`]`)
	return sb.str()
}

fn (mut app StudioDesktopApp) handle_mcp_call_tool(msg ipc.Message) !string {
	if app.mcp_server == unsafe { nil } {
		return error('desktop.mcp.call_tool: embedded science-mcp is disabled')
	}
	req := json2.decode[McpCallPayload](msg.payload) or {
		return error('desktop.mcp.call_tool: invalid JSON payload: ${err}')
	}
	if smcp_tools.is_forbidden_exec_tool(req.name) {
		return error('desktop.mcp.call_tool: forbidden tool `${req.name}`')
	}
	args := if req.arguments.trim_space().len > 0 { req.arguments } else { '{}' }
	descs := smcp_tools.default_tool_descriptors(app.mcp_server.policy)
	for d in descs {
		if d.tool.name == req.name {
			res := d.handler(args, app.mcp_server.policy)!
			ui_uri := extract_mcp_ui_uri(d.tool.meta)
			return '{"tool":${json2.encode(req.name)},"ui_uri":${json2.encode(ui_uri)},"result":${json2.encode(res)}}'
		}
	}
	return error('desktop.mcp.call_tool: unknown tool `${req.name}`')
}

fn (mut app StudioDesktopApp) handle_mcp_list_ui(_ ipc.Message) !string {
	return json2.encode(smcp_ui.default_ui_views(), prettify: true)
}

fn (mut app StudioDesktopApp) handle_mcp_read_ui(msg ipc.Message) !string {
	req := json2.decode[McpReadUiPayload](msg.payload) or {
		return error('desktop.mcp.read_ui: invalid JSON payload: ${err}')
	}
	slug := req.slug.trim_space().all_after('ui://vlang-science/')
	html_doc := smcp_ui.render_ui_view(slug)!
	return json2.encode({
		'slug': slug
		'csp':  mcp_app_csp
		'html': html_doc
	})
}

fn (mut app StudioDesktopApp) handle_mcp_server_card(_ ipc.Message) !string {
	if app.mcp_server == unsafe { nil } {
		return error('desktop.mcp.server_card: embedded science-mcp is disabled')
	}
	return app.mcp_server.server_card_json()
}

fn (mut app StudioDesktopApp) handle_crdt_apply(msg ipc.Message) !string {
	req := json2.decode[CrdtApplyPayload](msg.payload) or {
		return error('desktop.crdt.apply: invalid JSON payload: ${err}')
	}
	app.mu.lock()
	defer { app.mu.unlock() }
	mut buf := if existing := app.crdt_buffers[req.cell_id] {
		existing
	} else {
		mut initial := ''
		for c in app.notebook.cells {
			if c.id == req.cell_id {
				initial = c.source
				break
			}
		}
		core.new_cell_text_buffer(req.cell_id, req.actor_id, initial)!
	}
	if req.delete > 0 {
		buf.delete(req.index, req.delete)!
	}
	if req.insert.len > 0 {
		buf.insert(req.index, req.insert)!
	}
	buf.sync_to_notebook(mut app.notebook)!
	app.crdt_buffers[req.cell_id] = buf
	return json2.encode({
		'cell_id': req.cell_id
		'text':    buf.text()
	})
}

fn (mut app StudioDesktopApp) handle_security_status(_ ipc.Message) !string {
	return '{"require_sandbox":true,"freeze_prototype":true,"bridge_main_frame_only":true,"deep_link_scheme":"${studio_deep_link_scheme}","file_associations":${json2.encode(studio_file_associations())},"wired_plugins":${json2.encode(studio_wired_vulpi_plugins())},"windows":{"main_commands":${allowed_studio_commands().len + allowed_vulpi_plugin_commands().len},"inspector_commands":${allowed_inspector_commands().len},"mcp_app_commands":${allowed_mcp_app_commands().len}},"sandbox":{"allow_shell":false,"allow_network":false,"allow_arbitrary_codegen":false,"max_cells":${app.policy.max_cells}}}'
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
