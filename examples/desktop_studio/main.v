module main

import os
import studio.desktop
import vulpi.runtime

fn main() {
	if '--gui' in os.args || os.getenv('STUDIO_DESKTOP_GUI') == '1' {
		desktop.run_studio_desktop(debug: os.getenv('STUDIO_DESKTOP_DEBUG') == '1') or {
			eprintln('studio desktop GUI failed: ${err}')
			exit(1)
		}
		return
	}

	tmp_store := os.join_path(os.temp_dir(), 'studio_desktop_example_${os.getpid()}')
	defer {
		os.rmdir_all(tmp_store) or {}
	}
	mut app := desktop.new_studio_desktop_app(storage_dir: tmp_store) or { panic(err) }
	mut mock := runtime.MockBackend{}
	health := app.run_headless_smoke(mut mock) or { panic(err) }
	println('Studio desktop headless smoke OK: created=${mock.created_count()} destroyed=${mock.destroyed_count()} health=${health}')
}
