module main

import os
import studio.desktop

fn main() {
	debug_mode := os.getenv('STUDIO_DESKTOP_DEBUG') == '1'
	desktop.run_studio_desktop(
		debug: debug_mode
	) or {
		eprintln('studio desktop failed: ${err}')
		exit(1)
	}
}
