module desktop

import os
import vulpi.plugins.terminal as vterm

// studio_deep_link_scheme is the custom URL scheme registered by Vlang Science Studio.
pub const studio_deep_link_scheme = 'vlang-studio'

// inspector_window_name is the capability-isolated read-only visualizer popout window identifier.
pub const inspector_window_name = 'inspector'

// mcp_app_window_name is the zero-native-plugin sandboxed ChildWebview/window identifier for `ui://` MCP Apps.
pub const mcp_app_window_name = 'mcp-app'

// studio_file_associations returns the file extensions associated with Vlang Science Studio.
pub fn studio_file_associations() []string {
	return ['.vnb.json', '.ipynb', '.csv', '.parquet', '.arrow', '.gguf']
}

// studio_wired_vulpi_plugins returns the list of Vulpi v0.25.0 plugins wired into Studio Desktop.
pub fn studio_wired_vulpi_plugins() []string {
	return [
		'plugin-dialog',
		'plugin-file-drop',
		'plugin-sql',
		'plugin-store',
		'plugin-storage',
		'plugin-secure-storage',
		'plugin-menu',
		'plugin-tray',
		'plugin-clipboard',
		'plugin-notification',
		'plugin-printing',
		'plugin-window-state',
		'plugin-global-shortcut',
		'plugin-single-instance',
		'plugin-deep-link',
		'plugin-updater',
		'plugin-opener',
		'plugin-osinfo',
		'plugin-power',
		'plugin-i18n',
		'plugin-confinement',
		'plugin-terminal',
	]
}

// studio_terminal_policy builds a confined, opt-in `TerminalPolicy` backed by `libwitty-vt`
// with pure-V VT fallback and working directory restricted to `workspace_root`.
pub fn studio_terminal_policy(workspace_root string, allow_shells bool) vterm.TerminalPolicy {
	root := if workspace_root.trim_space().len > 0 {
		workspace_root.trim_space()
	} else {
		os.getwd()
	}
	return vterm.TerminalPolicy{
		allowed_commands:     ['v', 'vulpi', 'science-mcp', 'git']
		allow_default_shells: allow_shells
		allowed_cwd_roots:    [root]
		max_sessions:         4
		max_scrollback:       5000
		prefer_witty_vt:      true
	}
}

// studio_native_menu_json returns the native OS menu specification for Vulpi `menu.set`.
pub fn studio_native_menu_json() string {
	return '{"items":[{"id":"file","label":"File","submenu":[{"id":"file.new","label":"New Notebook","accelerator":"CmdOrCtrl+N"},{"id":"file.open","label":"Open Notebook...","accelerator":"CmdOrCtrl+O"},{"id":"file.import_ipynb","label":"Import Jupyter .ipynb..."},{"id":"file.export_ipynb","label":"Export Jupyter .ipynb"},{"id":"file.export_pdf","label":"Export Lab Report PDF","accelerator":"CmdOrCtrl+P"}]},{"id":"run","label":"Run","submenu":[{"id":"run.dirty","label":"Run Dirty Cells","accelerator":"CmdOrCtrl+Enter"},{"id":"run.all","label":"Run All Cells (Parallel)","accelerator":"CmdOrCtrl+Shift+Enter"}]},{"id":"view","label":"View","submenu":[{"id":"view.palette","label":"Command Palette","accelerator":"CmdOrCtrl+K"},{"id":"view.terminal","label":"Toggle Witty Terminal","accelerator":"CmdOrCtrl+`"},{"id":"view.inspector","label":"Detach Visualizer Inspector"}]}]}'
}
