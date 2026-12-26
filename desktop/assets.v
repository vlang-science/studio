module desktop

import vulpi.webview

// app_origin is the canonical custom-protocol origin for the Studio desktop UI.
pub const app_origin = 'vulpi://app'

// app_entry_url is the initial document URL loaded by the Studio desktop window.
pub const app_entry_url = 'vulpi://app/index.html'

// studio_csp is the strict Content-Security-Policy applied to `vulpi://app/` assets.
pub const studio_csp = "default-src 'self' vulpi:; script-src 'self' vulpi:; style-src 'self' 'unsafe-inline' vulpi:; img-src 'self' data: blob: vulpi: asset:; font-src 'self' data: vulpi:; connect-src 'self' http://127.0.0.1:* http://localhost:*; frame-src 'self' blob: data:; object-src 'none'; base-uri 'self' vulpi:; frame-ancestors 'none'"

// mcp_app_csp is the isolated zero-network CSP enforced on sandboxed `ui://vlang-science/*` MCP Apps.
pub const mcp_app_csp = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; font-src data:; connect-src 'none'; object-src 'none'; base-uri 'none'"

// embedded_assets returns the compile-time embedded `desktop/dist/` frontend assets.
pub fn embedded_assets() map[string][]u8 {
	mut assets := map[string][]u8{}
	assets['index.html'] = $embed_file('dist/index.html').to_bytes()
	assets['assets/studio.js'] = $embed_file('dist/assets/studio.js').to_bytes()
	assets['assets/studio.css'] = $embed_file('dist/assets/studio.css').to_bytes()
	return assets
}

// register_embedded_assets registers all embedded Studio frontend assets on the default `ProtocolRegistry`.
pub fn register_embedded_assets() ! {
	mut reg := webview.default_protocol_registry()
	register_embedded_assets_on(mut reg)!
}

// register_embedded_assets_on registers embedded Studio frontend assets and strict CSP on `reg`.
pub fn register_embedded_assets_on(mut reg webview.ProtocolRegistry) ! {
	reg.set_csp(studio_csp)
	reg.register_assets_map(embedded_assets())!
}
