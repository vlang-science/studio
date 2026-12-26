module core

import json2
import os
import science_mcp.tools as smcp_tools
import strconv
import studio.viz

fn default_mcp_tool_policy() smcp_tools.ToolPolicy {
	return smcp_tools.default_tool_policy(os.getwd())
}

fn extended_kernel_descriptors() []KernelDescriptor {
	return [
		KernelDescriptor{
			id:          'vsl.linear_solve'
			domain:      'vsl'
			description: 'Solves bounded dense A*x = b systems via vsl.la.den_solve with residual verification'
		},
		KernelDescriptor{
			id:          'vsl.fft_spectrum'
			domain:      'vsl'
			description: 'Computes bounded 1D complex FFT spectrum via vsl.fft and renders a spectral bar SVG'
		},
		KernelDescriptor{
			id:          'vsl.roots_integrate'
			domain:      'vsl'
			description: 'Runs bisection/secant root finding (vsl.roots) and Simpson/trapezoidal quadrature (vsl.integrate)'
		},
		KernelDescriptor{
			id:          'vsl.ml_pca_kmeans'
			domain:      'vsl'
			description: 'Runs bounded Principal Component Analysis or K-Means++ clustering via vsl.ml'
		},
		KernelDescriptor{
			id:          'vtl.tensor_svd'
			domain:      'vtl'
			description: 'Computes bounded tensor SVD, covariance, correlation, or matmul via vtl.la'
		},
		KernelDescriptor{
			id:          'vtl.autograd_check'
			domain:      'vtl'
			description: 'Verifies analytical VTL backpropagation gradients against finite differences'
		},
		KernelDescriptor{
			id:          'vtl.layer_flops'
			domain:      'vtl'
			description: 'Estimates neural network parameter counts, dtype memory, and FLOPs across layer stacks'
		},
		KernelDescriptor{
			id:          'vdl.filter_aggregate'
			domain:      'vdl'
			description: 'Runs LazyFrame filter, group_by_agg, and explain() query plan inspection on inline CSV'
		},
		KernelDescriptor{
			id:          'vdl.sketches_profile'
			domain:      'vdl'
			description: 'Computes HyperLogLog approx_nunique and SpaceSaving/CountMin top-K sketches via vlib/x/sketches'
		},
		KernelDescriptor{
			id:          'vql.statevector_sim'
			domain:      'vql'
			description: 'Simulates multi-qubit statevector, density-matrix with Kraus noise, or stabilizer circuits via vql.sim'
		},
		KernelDescriptor{
			id:          'vql.qasm3_analyze'
			domain:      'vql'
			description: 'Parses and statically unrolls OpenQASM 3 programs via vql.core.parse_qasm3_program'
		},
		KernelDescriptor{
			id:          'vql.qec_decoder_bench'
			domain:      'vql'
			description: 'Evaluates MWPM, Union-Find, and syndrome decoders on Steane/surface/repetition codes via vql.qec'
		},
		KernelDescriptor{
			id:          'vql.vqe_qaoa'
			domain:      'vql'
			description: 'Runs bounded H2 VQE, MaxCut QAOA, or GHZ entanglement entropy/fidelity via vql.algo & vql.qis'
		},
		KernelDescriptor{
			id:          'vpqc.selftest_params'
			domain:      'vpqc'
			description: 'Inspects FIPS 203/204/205 & X25519+ML-KEM-768 sizes and zero-secret ephemeral self-tests'
		},
		KernelDescriptor{
			id:          'vpqc.migration_audit'
			domain:      'vpqc'
			description: 'Runs read-only NIST IR 8547 PQC readiness audit across algorithms, OIDs, source text, or v.mod'
		},
		KernelDescriptor{
			id:          'llama.gguf_inspect'
			domain:      'llama'
			description: 'Inspects bounded GGUF v2/v3 model headers, metadata KV pairs, and tensor quantization maps'
		},
		KernelDescriptor{
			id:          'llama.memory_budget'
			domain:      'llama'
			description: 'Estimates LLM weights, GQA KV-cache, and activation memory budgets across quantization tiers'
		},
		KernelDescriptor{
			id:          'langchainv.prompt_render'
			domain:      'langchainv'
			description: 'Renders LangChainV StringTemplate prompts with automatic x.secret redaction'
		},
		KernelDescriptor{
			id:          'langchainv.lsh_dedup'
			domain:      'langchainv'
			description: 'Computes MinHash Jaccard and SimHash document deduplication similarity via vlib/x/lsh'
		},
		KernelDescriptor{
			id:          'langchainv.eval_trace'
			domain:      'langchainv'
			description: 'Grades agent outputs, tool trajectories, and budgets via langchainv.evals with redacted OTLP trace'
		},
		KernelDescriptor{
			id:          'vsciml.pinn_heat'
			domain:      'vsciml'
			description: 'Trains a 1D Heat equation PINN or runs Neural ODE forward + adjoint gradient sensitivity'
		},
		KernelDescriptor{
			id:          'vsciml.sindy_uq'
			domain:      'vsciml'
			description: 'Discovers sparse ODE equations via SINDy STLSQ or fits Bayesian Laplace 1D UQ intervals'
		},
		KernelDescriptor{
			id:          'vsim.robotics_mpc_rl'
			domain:      'vsim'
			description: 'Runs simulation-only DoublePendulum, Planar2LinkArm, MPC, or RL CartPole with safety interlocks'
		},
		KernelDescriptor{
			id:          'mcp.tool_run'
			domain:      'mcp'
			description: 'Executes any of the 32 bounded Science-MCP tools in-process with linked ui:// MCP App metadata'
		},
	]
}

fn dispatch_extended_kernel(cell Cell) !CellOutput {
	return match cell.kernel {
		'vsl.linear_solve' { run_vsl_linear_solve_kernel(cell)! }
		'vsl.fft_spectrum' { run_vsl_fft_spectrum_kernel(cell)! }
		'vsl.roots_integrate' { run_vsl_roots_integrate_kernel(cell)! }
		'vsl.ml_pca_kmeans' { run_vsl_ml_pca_kmeans_kernel(cell)! }
		'vtl.tensor_svd' { run_vtl_tensor_svd_kernel(cell)! }
		'vtl.autograd_check' { run_vtl_autograd_check_kernel(cell)! }
		'vtl.layer_flops' { run_vtl_layer_flops_kernel(cell)! }
		'vdl.filter_aggregate' { run_vdl_filter_aggregate_kernel(cell)! }
		'vdl.sketches_profile' { run_vdl_sketches_profile_kernel(cell)! }
		'vql.statevector_sim' { run_vql_statevector_sim_kernel(cell)! }
		'vql.qasm3_analyze' { run_vql_qasm3_analyze_kernel(cell)! }
		'vql.qec_decoder_bench' { run_vql_qec_decoder_bench_kernel(cell)! }
		'vql.vqe_qaoa' { run_vql_vqe_qaoa_kernel(cell)! }
		'vpqc.selftest_params' { run_vpqc_selftest_params_kernel(cell)! }
		'vpqc.migration_audit' { run_vpqc_migration_audit_kernel(cell)! }
		'llama.gguf_inspect' { run_llama_gguf_inspect_kernel(cell)! }
		'llama.memory_budget' { run_llama_memory_budget_kernel(cell)! }
		'langchainv.prompt_render' { run_langchainv_prompt_render_kernel(cell)! }
		'langchainv.lsh_dedup' { run_langchainv_lsh_dedup_kernel(cell)! }
		'langchainv.eval_trace' { run_langchainv_eval_trace_kernel(cell)! }
		'vsciml.pinn_heat' { run_vsciml_pinn_heat_kernel(cell)! }
		'vsciml.sindy_uq' { run_vsciml_sindy_uq_kernel(cell)! }
		'vsim.robotics_mpc_rl' { run_vsim_robotics_mpc_rl_kernel(cell)! }
		'mcp.tool_run' { run_mcp_tool_kernel(cell)! }
		else { return error('sandbox: unsupported extended kernel `${cell.kernel}`') }
	}
}

fn json_arg_or_default(cell Cell, default_json string) string {
	if raw := cell.params['args_json'] {
		if raw.trim_space().len > 0 {
			return raw
		}
	}
	if cell.source.trim_space().starts_with('{') {
		return cell.source.trim_space()
	}
	return default_json
}

fn run_vsl_linear_solve_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"a":[[4.0,1.0,0.0],[1.0,3.0,1.0],[0.0,1.0,2.0]],"b":[5.0,5.0,3.0]}')
	res := smcp_tools.run_vsl_solve_linear(args, default_mcp_tool_policy())!
	parsed := json2.decode[json2.Any](res) or { json2.Any(map[string]json2.Any{}) }
	mp := parsed.as_map()
	mut bars := []viz.BarItem{}
	if xs := mp['solution'] {
		for idx, val in xs.as_array() {
			bars << viz.BarItem{
				label:       'x[${idx}]'
				value:       val.f64()
				color_index: idx % 5
			}
		}
	}
	svg := if bars.len > 0 {
		viz.render_bar_chart_svg(bars, viz.BarChartConfig{
			title:   if cell.title.len > 0 {
				cell.title
			} else {
				'VSL Dense Linear Solve (A*x = b)'
			}
			y_label: 'x[i]'
		})!
	} else {
		''
	}
	return CellOutput{
		mime:         if svg.len > 0 { 'image/svg+xml' } else { 'application/json' }
		text:         'VSL Linear Solve: dim=${bars.len}'
		json_payload: res
		svg:          svg
		metrics:      {
			'dimension': f64(bars.len)
		}
	}
}

fn run_vsl_fft_spectrum_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"signal":[0.0,0.7071,1.0,0.7071,0.0,-0.7071,-1.0,-0.7071,0.0,0.7071,1.0,0.7071,0.0,-0.7071,-1.0,-0.7071],"sample_rate":16.0,"top_k":6}')
	res := smcp_tools.run_vsl_fft_spectrum(args, default_mcp_tool_policy())!
	parsed := json2.decode[json2.Any](res) or { json2.Any(map[string]json2.Any{}) }
	mp := parsed.as_map()
	mut bars := []viz.BarItem{}
	if peaks := mp['top_bins'] {
		for idx, item in peaks.as_array() {
			im := item.as_map()
			freq := (im['frequency_hz'] or { json2.Any(f64(idx)) }).f64()
			mag := (im['magnitude'] or { json2.Any(0.0) }).f64()
			bars << viz.BarItem{
				label:       '${freq:.1f}Hz'
				value:       mag
				color_index: idx % 5
			}
		}
	}
	svg := if bars.len > 0 {
		viz.render_bar_chart_svg(bars, viz.BarChartConfig{
			title:   if cell.title.len > 0 { cell.title } else { 'VSL 1D FFT Magnitude Spectrum' }
			y_label: '|X(f)|'
		})!
	} else {
		''
	}
	dom_freq := (mp['dominant_frequency_hz'] or { json2.Any(0.0) }).f64()
	return CellOutput{
		mime:         if svg.len > 0 { 'image/svg+xml' } else { 'application/json' }
		text:         'VSL FFT Spectrum: dominant=${dom_freq:.3f} Hz (${bars.len} top bins)'
		json_payload: res
		svg:          svg
		metrics:      {
			'dominant_hz': dom_freq
		}
	}
}

fn run_vsl_roots_integrate_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"operation":"root_bisection","family":"polynomial","coeffs":[-2.0,0.0,1.0],"a":0.0,"b":2.0,"tol":1e-9}')
	res := smcp_tools.run_vsl_roots_integrate(args, default_mcp_tool_policy())!
	return CellOutput{
		mime:         'application/json'
		text:         'VSL Roots/Quadrature completed'
		json_payload: res
	}
}

fn run_vsl_ml_pca_kmeans_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"algorithm":"kmeans","data":[[1.0,1.1],[1.2,0.9],[0.8,1.0],[5.0,5.2],[5.1,4.8],[4.9,5.1]],"k":2,"epochs":40,"seed":42}')
	res := smcp_tools.run_vsl_ml_analyze(args, default_mcp_tool_policy())!
	return CellOutput{
		mime:         'application/json'
		text:         'VSL Classical ML (PCA / K-Means) completed'
		json_payload: res
	}
}

fn run_vtl_tensor_svd_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"operation":"svd","matrix":[[3.0,1.0,0.0],[1.0,3.0,0.0],[0.0,0.0,1.5]]}')
	res := smcp_tools.run_vtl_tensor_stats(args, default_mcp_tool_policy())!
	parsed := json2.decode[json2.Any](res) or { json2.Any(map[string]json2.Any{}) }
	mp := parsed.as_map()
	mut bars := []viz.BarItem{}
	if svs := mp['singular_values'] {
		for idx, v in svs.as_array() {
			bars << viz.BarItem{
				label:       's${idx + 1}'
				value:       v.f64()
				color_index: idx % 5
			}
		}
	}
	svg := if bars.len > 0 {
		viz.render_bar_chart_svg(bars, viz.BarChartConfig{
			title:   if cell.title.len > 0 {
				cell.title
			} else {
				'VTL Tensor Singular Value Spectrum'
			}
			y_label: 'sigma'
		})!
	} else {
		''
	}
	return CellOutput{
		mime:         if svg.len > 0 { 'image/svg+xml' } else { 'application/json' }
		text:         'VTL Tensor SVD/LA completed (${bars.len} singular values)'
		json_payload: res
		svg:          svg
		metrics:      {
			'singular_values': f64(bars.len)
		}
	}
}

fn run_vtl_autograd_check_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"expression":"quadratic","values":[1.5,-2.0,0.75],"eps":1e-5,"tolerance":1e-4}')
	res := smcp_tools.run_vtl_autograd_check(args, default_mcp_tool_policy())!
	return CellOutput{
		mime:         'application/json'
		text:         'VTL Autograd forward/backward gradcheck completed'
		json_payload: res
	}
}

fn run_vtl_layer_flops_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"batch_size":8,"dtype":"f16","layers":[{"type":"linear","in_features":512,"out_features":2048},{"type":"linear","in_features":2048,"out_features":512}]}')
	res := smcp_tools.run_vtl_layer_analyzer(args, default_mcp_tool_policy())!
	return CellOutput{
		mime:         'application/json'
		text:         'VTL Layer Shape & FLOP analysis completed'
		json_payload: res
	}
}

fn run_vdl_filter_aggregate_kernel(cell Cell) !CellOutput {
	// Always execute on inline CSV without external filesystem traversal.
	csv_text := cell.params['csv'] or {
		'region,category,revenue\nnorth,quantum,120.0\nnorth,ai,240.0\nsouth,quantum,180.0\nsouth,ai,310.0\n'
	}
	group_col := cell.params['group_col'] or { 'region' }
	agg_col := cell.params['agg_col'] or { 'revenue' }
	mut synth := cell
	synth.params = {
		'csv':       csv_text
		'group_col': group_col
		'agg_col':   agg_col
	}
	return run_vdl_query_kernel(synth)
}

fn run_vdl_sketches_profile_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"values":["alpha","beta","alpha","gamma","beta","alpha","delta","alpha","beta","epsilon"],"top_k":5,"hll_precision":10}')
	res := smcp_tools.run_vdl_profile_sketches(args, default_mcp_tool_policy())!
	parsed := json2.decode[json2.Any](res) or { json2.Any(map[string]json2.Any{}) }
	mp := parsed.as_map()
	mut bars := []viz.BarItem{}
	if top := mp['approx_top_k'] {
		for idx, item in top.as_array() {
			im := item.as_map()
			lbl := (im['item'] or { json2.Any('k${idx}') }).str()
			cnt := (im['count'] or { json2.Any(0.0) }).f64()
			bars << viz.BarItem{
				label:       lbl
				value:       cnt
				color_index: idx % 5
			}
		}
	}
	svg := if bars.len > 0 {
		viz.render_bar_chart_svg(bars, viz.BarChartConfig{
			title:   if cell.title.len > 0 {
				cell.title
			} else {
				'VDL Streaming Sketches Top-K Frequency'
			}
			y_label: 'count'
		})!
	} else {
		''
	}
	approx_u := (mp['approx_nunique'] or { json2.Any(0.0) }).f64()
	return CellOutput{
		mime:         if svg.len > 0 { 'image/svg+xml' } else { 'application/json' }
		text:         'VDL Sketches: approx_nunique=${approx_u:.1f}, top_k=${bars.len}'
		json_payload: res
		svg:          svg
		metrics:      {
			'approx_nunique': approx_u
		}
	}
}

fn run_vql_statevector_sim_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"backend":"statevector","n_qubits":3,"preset":"ghz","shots":512,"seed":42}')
	res := smcp_tools.run_vql_simulate_circuit(args, default_mcp_tool_policy())!
	parsed := json2.decode[json2.Any](res) or { json2.Any(map[string]json2.Any{}) }
	mp := parsed.as_map()
	mut bars := []viz.BarItem{}
	if probs := mp['probabilities'] {
		pm := probs.as_map()
		mut keys := pm.keys()
		keys.sort()
		for idx, k in keys {
			if idx >= 12 {
				break
			}
			bars << viz.BarItem{
				label:       '|${k}>'
				value:       (pm[k] or { json2.Any(0.0) }).f64()
				color_index: idx % 5
			}
		}
	}
	svg := if bars.len > 0 {
		viz.render_bar_chart_svg(bars, viz.BarChartConfig{
			title:   if cell.title.len > 0 { cell.title } else { 'VQL Quantum State Probabilities' }
			y_label: 'P(state)'
		})!
	} else {
		''
	}
	return CellOutput{
		mime:         if svg.len > 0 { 'image/svg+xml' } else { 'application/json' }
		text:         'VQL Circuit Simulation completed (${bars.len} basis states)'
		json_payload: res
		svg:          svg
	}
}

fn run_vql_qasm3_analyze_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"qasm":"OPENQASM 3.0;\\nqubit[2] q;\\nh q[0];\\ncx q[0], q[1];\\n"}')
	res := smcp_tools.run_vql_qasm3_analyze(args, default_mcp_tool_policy())!
	return CellOutput{
		mime:         'application/json'
		text:         'VQL OpenQASM 3 static analysis completed'
		json_payload: res
	}
}

fn run_vql_qec_decoder_bench_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"code":"steane_7_1_3","decoder":"syndrome","p_x":0.01,"p_z":0.01,"shots":250,"seed":42}')
	res := smcp_tools.run_vql_qec_decode(args, default_mcp_tool_policy())!
	return CellOutput{
		mime:         'application/json'
		text:         'VQL QEC Decoder benchmark completed'
		json_payload: res
	}
}

fn run_vql_vqe_qaoa_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"mode":"entanglement_ghz","n_qubits":4}')
	res := smcp_tools.run_vql_variational_qis(args, default_mcp_tool_policy())!
	return CellOutput{
		mime:         'application/json'
		text:         'VQL Variational / QIS evaluation completed'
		json_payload: res
	}
}

fn run_vpqc_selftest_params_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"scheme":"ml-kem-768","run_selftest":true}')
	res := smcp_tools.run_vpqc_params_selftest(args, default_mcp_tool_policy())!
	parsed := json2.decode[json2.Any](res) or { json2.Any(map[string]json2.Any{}) }
	mp := parsed.as_map()
	scheme := (mp['scheme'] or { json2.Any('ml-kem-768') }).str()
	badge := viz.build_vlib_svg_badge('VPQC Zero-Secret', scheme, '#047857')!
	return CellOutput{
		mime:         'image/svg+xml'
		text:         'VPQC Zero-Secret Self-Test (${scheme}): private_keys_exported=false'
		json_payload: res
		svg:          badge
	}
}

fn run_vpqc_migration_audit_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"mode":"source_text","text":"import crypto.rsa\\nimport crypto.ecdsa\\nimport vpqc.mlkem\\nimport vpqc.mldsa\\n"}')
	res := smcp_tools.run_vpqc_audit_migration(args, default_mcp_tool_policy())!
	mut svg := ''
	if rep := viz.parse_pqc_migration_report_json(res) {
		svg = viz.render_pqc_risk_svg(rep, viz.VisualConfig{
			title: if cell.title.len > 0 {
				cell.title
			} else {
				'VPQC NIST IR 8547 Migration Readiness'
			}
		}) or { '' }
	}
	return CellOutput{
		mime:         if svg.len > 0 { 'image/svg+xml' } else { 'application/json' }
		text:         'VPQC NIST IR 8547 Read-Only Migration Audit completed'
		json_payload: res
		svg:          svg
	}
}

fn run_llama_gguf_inspect_kernel(cell Cell) !CellOutput {
	// If no workspace GGUF path is supplied, run memory budget metadata preview cleanly.
	if args_raw := cell.params['args_json'] {
		if args_raw.contains('"path"') {
			res := smcp_tools.run_llama_inspect_gguf(args_raw, default_mcp_tool_policy())!
			return CellOutput{
				mime:         'application/json'
				text:         'llama.v GGUF header inspection completed'
				json_payload: res
			}
		}
	}
	return run_llama_memory_budget_kernel(cell)
}

fn run_llama_memory_budget_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"params_billions":8.0,"quant":"q4_k_m","n_layers":32,"n_kv_heads":8,"head_dim":128,"context_length":8192,"batch_size":1,"kv_dtype":"f16"}')
	res := smcp_tools.run_llama_memory_budget(args, default_mcp_tool_policy())!
	parsed := json2.decode[json2.Any](res) or { json2.Any(map[string]json2.Any{}) }
	mp := parsed.as_map()
	w_gib := (mp['weights_gib'] or { json2.Any(0.0) }).f64()
	kv_gib := (mp['kv_cache_gib'] or { json2.Any(0.0) }).f64()
	act_gib := (mp['activations_gib'] or { json2.Any(0.0) }).f64()
	tot_gib := (mp['total_gib'] or { json2.Any(w_gib + kv_gib + act_gib) }).f64()
	svg := viz.render_bar_chart_svg([
		viz.BarItem{
			label:       'Weights'
			value:       w_gib
			color_index: 0
		},
		viz.BarItem{
			label:       'KV Cache'
			value:       kv_gib
			color_index: 1
		},
		viz.BarItem{
			label:       'Activations'
			value:       act_gib
			color_index: 2
		},
		viz.BarItem{
			label:       'Total'
			value:       tot_gib
			color_index: 3
		},
	], viz.BarChartConfig{
		title:   if cell.title.len > 0 {
			cell.title
		} else {
			'llama.v Local LLM Memory Budget (GiB)'
		}
		y_label: 'GiB'
		unit:    'GiB'
	})!
	return CellOutput{
		mime:         'image/svg+xml'
		text:         'llama.v Memory Budget: total=${tot_gib:.2f} GiB (weights=${w_gib:.2f}, kv=${kv_gib:.2f})'
		json_payload: res
		svg:          svg
		metrics:      {
			'kv_cache_gib': kv_gib
			'total_gib':    tot_gib
			'weights_gib':  w_gib
		}
	}
}

fn run_langchainv_prompt_render_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"template":"Analyze {{domain}} experiment for {{goal}} (key={{api_key}})","values":{"domain":"VSciML","goal":"PINN convergence","api_key":"demo-redacted"}}')
	res := smcp_tools.run_langchainv_render_prompt(args, default_mcp_tool_policy())!
	return CellOutput{
		mime:         'application/json'
		text:         'LangChainV Prompt rendered with x.secret redaction'
		json_payload: res
	}
}

fn run_langchainv_lsh_dedup_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"documents":["quantum error correction steane code syndrome","quantum error correction steane code decoder","post quantum cryptography ml kem lattice"],"threshold":0.4,"num_perm":64}')
	res := smcp_tools.run_langchainv_dedup_similarity(args, default_mcp_tool_policy())!
	return CellOutput{
		mime:         'application/json'
		text:         'LangChainV LSH/SimHash deduplication completed'
		json_payload: res
	}
}

fn run_langchainv_eval_trace_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"actual_output":"verified","expected_output":"verified","actual_tools":["vdl_query_summary","vsl_fft_spectrum"],"expected_tools":["vdl_query_summary","vsl_fft_spectrum"],"latency_ms":42,"max_latency_ms":500,"tokens_used":280,"max_tokens":2048}')
	res := smcp_tools.run_langchainv_eval_trace(args, default_mcp_tool_policy())!
	return CellOutput{
		mime:         'application/json'
		text:         'LangChainV Eval Grader & Secret-Redacted OTLP Trace completed'
		json_payload: res
	}
}

fn run_vsciml_pinn_heat_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"mode":"neural_ode","t_end":1.0,"epochs":15,"hidden_dim":4,"y0":[1.0,0.0],"seed":42}')
	res := smcp_tools.run_vsciml_heat_neural_ode(args, default_mcp_tool_policy())!
	return CellOutput{
		mime:         'application/json'
		text:         'VSciML Heat PINN / Neural ODE sensitivity completed'
		json_payload: res
	}
}

fn run_vsciml_sindy_uq_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"mode":"laplace_uq","xs":[0.0,0.25,0.5,0.75,1.0],"ys":[0.0,0.24,0.52,0.74,1.01],"query_xs":[0.1,0.5,0.9],"basis_degree":2,"noise_std":0.05}')
	res := smcp_tools.run_vsciml_sindy_uq(args, default_mcp_tool_policy())!
	return CellOutput{
		mime:         'application/json'
		text:         'VSciML SINDy / Bayesian Laplace UQ completed'
		json_payload: res
	}
}

fn run_vsim_robotics_mpc_rl_kernel(cell Cell) !CellOutput {
	args := json_arg_or_default(cell, '{"mode":"double_pendulum","steps":60,"dt":0.02,"theta1":0.4,"theta2":0.2}')
	res := smcp_tools.run_vsim_robotics_rl(args, default_mcp_tool_policy())!
	badge := viz.build_vlib_svg_badge('VSim Safety Gate', 'simulation_only', '#047857')!
	return CellOutput{
		mime:         'image/svg+xml'
		text:         'VSim Robotics/MPC/RL completed (simulation_only: true)'
		json_payload: res
		svg:          badge
		metrics:      {
			'simulation_only': 1.0
		}
	}
}

fn run_mcp_tool_kernel(cell Cell) !CellOutput {
	tool_name := (cell.params['tool'] or { 'ecosystem_version_check' }).trim_space()
	if smcp_tools.is_forbidden_exec_tool(tool_name) {
		return error('sandbox: forbidden MCP tool `${tool_name}`')
	}
	args := json_arg_or_default(cell, '{}')
	policy := default_mcp_tool_policy()
	descs := smcp_tools.default_tool_descriptors(policy)
	for desc in descs {
		if desc.tool.name == tool_name {
			output := desc.handler(args, policy)!
			return CellOutput{
				mime:         'application/json'
				text:         'Science-MCP tool `${tool_name}` executed cleanly'
				json_payload: output
				metrics:      {
					'output_bytes': f64(output.len)
				}
			}
		}
	}
	return error('mcp.tool_run: unknown Science-MCP tool `${tool_name}`')
}

fn parse_optional_int_param(params map[string]string, key string, fallback int) int {
	return strconv.atoi(params[key] or { '${fallback}' }) or { fallback }
}
