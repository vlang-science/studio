module main

import studio.core

fn main() {
	mut nb := core.new_notebook(
		id:          'quantum-pqc-ai-01'
		title:       'Quantum, Read-Only PQC Risk & AI Trace Studio'
		description: 'Demonstrates VQL Bloch/QEC cells, read-only vpqc.migration visualization, and AI eval traces'
	) or { panic(err) }

	nb.add_cell(core.Cell{
		id:     'bloch'
		title:  'Qubit Rotation on Bloch Sphere'
		kind:   .vql_bloch
		kernel: 'vql.bloch_circuit'
		params: {
			'theta': '1.04719755'
			'phi':   '0.78539816'
		}
	}) or { panic(err) }

	nb.add_cell(core.Cell{
		id:     'steane_qec'
		title:  'Steane [[7,1,3]] Syndrome Recovery'
		kind:   .vql_qec
		kernel: 'vql.qec_steane'
		params: {
			'qubit': '4'
			'pauli': 'x'
		}
	}) or { panic(err) }

	pqc_report := '{"target":"edge-gateway","standard":"NIST IR 8547 / NIST SP 800-227","findings":[{"source":"tls.v","line":18,"primitive":"ECDSA/ECDH","classification":"quantum-vulnerable","nist_reference":"NIST IR 8547","recommendation":"Migrate to ML-DSA-65 + X25519MLKEM768","v_snippet":"import vpqc.mldsa"}],"summary":{"total":3,"quantum_vulnerable":1,"quantum_weakened":0,"pqc_standardized":1,"hybrid_recommended":1,"migration_required":true,"files_scanned":4,"truncated":false}}'
	nb.add_cell(core.Cell{
		id:     'pqc_risk'
		title:  'Read-Only PQC Migration Posture'
		kind:   .viz_pqc_report
		kernel: 'viz.pqc_risk'
		params: {
			'report_json': pqc_report
		}
	}) or { panic(err) }

	trace_json := '{"trace_id":"eval-2026-12","agent_name":"science-mcp-agent","model":"local-coder","eval_score":0.96,"passed":true,"spans":[{"span_id":"1","parent_id":"","name":"prompt_guard","kind":"guard","start_ms":0.0,"duration_ms":1.8,"status":"ok","tokens":0},{"span_id":"2","parent_id":"1","name":"vdl_query","kind":"retriever","start_ms":1.8,"duration_ms":9.4,"status":"ok","tokens":140},{"span_id":"3","parent_id":"1","name":"answer","kind":"llm","start_ms":11.2,"duration_ms":34.5,"status":"ok","tokens":290}]}'
	nb.add_cell(core.Cell{
		id:     'ai_trace'
		title:  'Agent & Eval Waterfall'
		kind:   .viz_ai_trace
		kernel: 'viz.ai_trace'
		params: {
			'trace_json': trace_json
		}
	}) or { panic(err) }

	summary := core.run_notebook(mut nb, false) or { panic(err) }
	println('Executed ${summary.executed_cells.len} visualization cells in ${summary.total_ms:.2f} ms')
	for c in nb.cells {
		println('Cell ${c.id}: ${c.output.text} (svg_bytes=${c.output.svg.len})')
	}
}
