module main

import net.http
import studio.core
import studio.server

fn main() {
	mut nb := core.new_notebook(
		id:          'portal-embed-demo'
		title:       'Vlang Science Portal Static Notebook'
		description: 'Precomputed sandboxed notebook exported safely for vlang-science.github.io'
	) or { panic(err) }

	nb.add_cell(core.Cell{
		id:     'intro'
		title:  'Sandbox Contract'
		kind:   .markdown
		kernel: 'markdown.render'
		source: 'All cells execute strictly under SandboxPolicy (allow_shell=false, allow_network=false).'
	}) or { panic(err) }

	nb.add_cell(core.Cell{
		id:     'oscillator'
		title:  'Harmonic Oscillator (VSL RK45)'
		kind:   .vsl_ode
		kernel: 'vsl.ode_harmonic'
		params: {
			'omega': '2.0'
			'steps': '25'
		}
	}) or { panic(err) }

	mut handler := server.new_studio_handler(server.ServerConfig{}, nb) or { panic(err) }
	res := handler.handle(http.Request{
		method: .post
		url:    '/api/notebook/run'
		header: http.new_header_from_map({
			.host:         '127.0.0.1:8765'
			.origin:       'http://127.0.0.1:8765'
			.content_type: 'application/json'
		})
		data:   '{"only_dirty":true}'
	})
	println('Localhost StudioHandler status=${res.status_code}')

	bundle := server.export_static_bundle(handler.notebook, embed_title: 'Portal Embed') or {
		panic(err)
	}
	println('StaticBundle manifest: ${bundle.manifest_json}')
	println('StaticBundle HTML bytes=${bundle.html_fragment.len}, sha256=${bundle.bundle_sha256}')
}
