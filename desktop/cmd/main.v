module main

import os
import strconv
import studio.desktop
import studio.server

fn main() {
	if '--serve' in os.args {
		mut port := 8765
		for i, arg in os.args {
			if arg == '--port' && i + 1 < os.args.len {
				port = strconv.atoi(os.args[i + 1]) or { 8765 }
			}
		}
		nb := desktop.default_sample_notebook() or {
			eprintln('studio server init failed: ${err}')
			exit(1)
		}
		mut handler := server.new_studio_handler(server.ServerConfig{
			host:            '127.0.0.1'
			port:            port
			allowed_origins: ['http://127.0.0.1:${port}', 'http://localhost:${port}']
			enable_mcp:      true
		}, nb) or {
			eprintln('studio server handler failed: ${err}')
			exit(1)
		}
		handler.web_assets = desktop.embedded_assets()
		mut srv := server.new_http_server(handler.cfg, nb) or {
			eprintln('studio http server failed: ${err}')
			exit(1)
		}
		srv.handler = handler
		println('Vlang Science Studio listening on http://127.0.0.1:${port} (embedded MCP at /mcp)')
		srv.listen_and_serve()
		return
	}

	debug_mode := os.getenv('STUDIO_DESKTOP_DEBUG') == '1' || '--debug' in os.args
	desktop.run_studio_desktop(
		debug: debug_mode
	) or {
		eprintln('studio desktop failed: ${err}')
		exit(1)
	}
}
