module core

import json2

// PortSpec defines a typed input or output port on a visual node-flow pipeline node.
pub struct PortSpec {
pub:
	name      string
	data_type string
}

// PipelineNode represents one typed domain operation inside a Visual Node-Flow Pipeline.
pub struct PipelineNode {
pub:
	id      string
	label   string
	domain  string
	kernel  string
	x       f64
	y       f64
	inputs  []PortSpec
	outputs []PortSpec
pub mut:
	params map[string]string
	source string
	status string = 'idle'
	output CellOutput
}

// PipelineEdge connects an upstream node's output port to a downstream node's input port.
pub struct PipelineEdge {
pub:
	id        string
	from_node string
	from_port string = 'out'
	to_node   string
	to_port   string = 'in'
}

// VisualPipeline represents a typed visual node-flow workflow spanning all 10 Vlang Science domains.
pub struct VisualPipeline {
pub:
	id          string
	title       string
	description string
pub mut:
	nodes []PipelineNode
	edges []PipelineEdge
}

// PipelineExecutionResult holds the topological order, timings, and updated pipeline outputs.
pub struct PipelineExecutionResult {
pub:
	order    []string
	summary  ExecutionSummary
	pipeline VisualPipeline
}

// WorkflowTemplate describes a 1-click starter template in the 10-Domain Studio Template Gallery.
pub struct WorkflowTemplate {
pub:
	id          string
	domain      string
	title       string
	description string
	ui_uri      string
	pipeline    VisualPipeline
}

// validate_pipeline verifies node uniqueness, port/edge references, SandboxPolicy, and DAG acyclicity.
pub fn validate_pipeline(p VisualPipeline, policy SandboxPolicy) ![]string {
	validate_policy(policy)!
	if p.nodes.len == 0 {
		return error('core.validate_pipeline: pipeline must contain at least one node')
	}
	if p.nodes.len > policy.max_cells {
		return error('core.validate_pipeline: node count ${p.nodes.len} exceeds max_cells (${policy.max_cells})')
	}
	mut seen := map[string]bool{}
	for n in p.nodes {
		nid := n.id.trim_space()
		if nid.len == 0 {
			return error('core.validate_pipeline: node id must not be empty')
		}
		if nid in seen {
			return error('core.validate_pipeline: duplicate node id `${nid}`')
		}
		seen[nid] = true
		validate_kernel_request(policy, n.kernel, p.nodes.len, n.params, n.source)!
		if !is_registered_kernel(n.kernel) {
			return error('core.validate_pipeline: unregistered kernel `${n.kernel}` on node `${nid}`')
		}
	}
	for e in p.edges {
		if e.from_node !in seen {
			return error('core.validate_pipeline: edge references unknown from_node `${e.from_node}`')
		}
		if e.to_node !in seen {
			return error('core.validate_pipeline: edge references unknown to_node `${e.to_node}`')
		}
		if e.from_node == e.to_node {
			return error('core.validate_pipeline: self-loop edge on `${e.from_node}`')
		}
	}
	nb := pipeline_to_notebook(p, policy)!
	return nb.topological_order()!
}

// pipeline_to_notebook converts a `VisualPipeline` into a deterministic reactive `Notebook` (`.vnb.json`).
pub fn pipeline_to_notebook(p VisualPipeline, policy SandboxPolicy) !Notebook {
	validate_policy(policy)!
	mut nb := new_notebook(
		id:          if p.id.trim_space().len > 0 { p.id.trim_space() } else { 'pipeline-nb' }
		title:       if p.title.trim_space().len > 0 { p.title } else { 'Visual Pipeline Notebook' }
		description: p.description
		policy:      policy
		metadata:    {
			'origin': 'visual_pipeline'
		}
	)!
	mut deps_map := map[string][]string{}
	for e in p.edges {
		if e.from_node !in deps_map[e.to_node] {
			deps_map[e.to_node] << e.from_node
		}
	}
	// Build nodes in dependency-safe insertion order using iterative resolution.
	mut added := map[string]bool{}
	mut remaining := p.nodes.clone()
	for remaining.len > 0 {
		mut progressed := false
		mut next_rem := []PipelineNode{}
		for n in remaining {
			deps := deps_map[n.id] or { []string{} }
			mut ready := true
			for d in deps {
				if d !in added {
					ready = false
					break
				}
			}
			if !ready {
				next_rem << n
				continue
			}
			kind := cell_kind_from_kernel(n.kernel)!
			mut params := n.params.clone()
			if deps.len > 0 && n.kernel in ['vsl.stats_summary', 'viz.line_plot'] {
				if 'upstream_cell' !in params {
					params['upstream_cell'] = deps[0]
				}
			}
			nb.add_cell(Cell{
				id:         n.id
				title:      if n.label.len > 0 { n.label } else { n.id }
				kind:       kind
				kernel:     n.kernel
				depends_on: deps
				params:     params
				source:     n.source
			})!
			added[n.id] = true
			progressed = true
		}
		if !progressed {
			return error('core.pipeline_to_notebook: dependency cycle or unresolved edge detected')
		}
		remaining = next_rem.clone()
	}
	return nb
}

// notebook_to_pipeline converts a reactive `Notebook` into a laid-out `VisualPipeline`.
pub fn notebook_to_pipeline(nb Notebook) VisualPipeline {
	waves := dag_levels(nb) or {
		mut fallback := [][]string{}
		for c in nb.cells {
			fallback << [c.id]
		}
		fallback
	}
	mut pos_x := map[string]f64{}
	mut pos_y := map[string]f64{}
	for w_idx, wave in waves {
		for r_idx, cid in wave {
			pos_x[cid] = 48.0 + f64(w_idx) * 280.0
			pos_y[cid] = 48.0 + f64(r_idx) * 164.0
		}
	}
	mut nodes := []PipelineNode{cap: nb.cells.len}
	mut edges := []PipelineEdge{}
	for c in nb.cells {
		domain := kernel_domain(c.kernel)
		nodes << PipelineNode{
			id:      c.id
			label:   if c.title.len > 0 { c.title } else { c.id }
			domain:  domain
			kernel:  c.kernel
			x:       pos_x[c.id] or { 48.0 }
			y:       pos_y[c.id] or { 48.0 }
			inputs:  [PortSpec{
				name:      'in'
				data_type: 'series|table|json'
			}]
			outputs: [PortSpec{
				name:      'out'
				data_type: c.output.mime
			}]
			params:  c.params.clone()
			source:  c.source
			status:  status_to_string(c.status)
			output:  c.output
		}
		for dep in c.depends_on {
			edges << PipelineEdge{
				id:        'e_${dep}_${c.id}'
				from_node: dep
				from_port: 'out'
				to_node:   c.id
				to_port:   'in'
			}
		}
	}
	return VisualPipeline{
		id:          nb.id
		title:       nb.title
		description: nb.description
		nodes:       nodes
		edges:       edges
	}
}

fn kernel_domain(kernel string) string {
	for k in registered_kernels() {
		if k.id == kernel {
			return k.domain
		}
	}
	return 'studio'
}

// execute_pipeline validates and runs a `VisualPipeline` through the parallel DAG scheduler under `SandboxPolicy`.
pub fn execute_pipeline(mut p VisualPipeline, policy SandboxPolicy) !PipelineExecutionResult {
	order := validate_pipeline(p, policy)!
	mut nb := pipeline_to_notebook(p, policy)!
	summary := run_notebook_parallel(mut nb, only_dirty: false)!
	mut out_by_id := map[string]Cell{}
	for c in nb.cells {
		out_by_id[c.id] = c
	}
	for i in 0 .. p.nodes.len {
		if c := out_by_id[p.nodes[i].id] {
			p.nodes[i].status = status_to_string(c.status)
			p.nodes[i].output = c.output
		}
	}
	return PipelineExecutionResult{
		order:    order
		summary:  summary
		pipeline: p
	}
}

// pipeline_from_json decodes a `VisualPipeline` JSON document safely.
pub fn pipeline_from_json(raw string) !VisualPipeline {
	trimmed := raw.trim_space()
	if trimmed.len == 0 {
		return error('core.pipeline_from_json: empty input')
	}
	if trimmed.len > 2 * 1024 * 1024 {
		return error('core.pipeline_from_json: input exceeds 2 MiB limit')
	}
	return json2.decode[VisualPipeline](trimmed) or {
		return error('core.pipeline_from_json: invalid JSON: ${err}')
	}
}

// starter_templates returns 10 curated 1-click starter workflows covering every Vlang Science domain.
pub fn starter_templates() []WorkflowTemplate {
	return [
		WorkflowTemplate{
			id:          'tpl-vsl-oscillator-fft'
			domain:      'vsl'
			title:       'VSL ODE, FFT Spectrum & Linear Solve'
			description: 'Integrate a damped harmonic oscillator, compute descriptive statistics, run 1D FFT spectral analysis, and solve a dense linear system.'
			ui_uri:      'ui://vlang-science/vsl'
			pipeline:    VisualPipeline{
				id:          'tpl-vsl-oscillator-fft'
				title:       'VSL Scientific Computing Pipeline'
				description: 'ODE integration, statistics, FFT spectrum, and dense linear algebra'
				nodes:       [
					PipelineNode{
						id:     'ode_sim'
						label:  'Harmonic ODE (RK45)'
						domain: 'vsl'
						kernel: 'vsl.ode_harmonic'
						x:      48
						y:      48
						params: {
							'omega':   '2.4'
							'damping': '0.16'
							'steps':   '40'
							't_end':   '6.0'
						}
					},
					PipelineNode{
						id:     'ode_stats'
						label:  'Trajectory Stats'
						domain: 'vsl'
						kernel: 'vsl.stats_summary'
						x:      340
						y:      48
						params: {
							'upstream_cell': 'ode_sim'
						}
					},
					PipelineNode{
						id:     'fft_spec'
						label:  '1D FFT Spectrum'
						domain: 'vsl'
						kernel: 'vsl.fft_spectrum'
						x:      48
						y:      220
					},
					PipelineNode{
						id:     'lin_solve'
						label:  'Dense Linear Solve'
						domain: 'vsl'
						kernel: 'vsl.linear_solve'
						x:      340
						y:      220
					},
				]
				edges:       [
					PipelineEdge{
						id:        'e_ode_stats'
						from_node: 'ode_sim'
						to_node:   'ode_stats'
					},
				]
			}
		},
		WorkflowTemplate{
			id:          'tpl-vtl-tensor-autograd'
			domain:      'vtl'
			title:       'VTL Tensor SVD, Autograd & Layer FLOPs'
			description: 'Inspect tensor distributions, compute singular values, verify backpropagation gradients, and budget neural layer FLOPs.'
			ui_uri:      'ui://vlang-science/vtl'
			pipeline:    VisualPipeline{
				id:          'tpl-vtl-tensor-autograd'
				title:       'VTL Deep Learning & Tensor Pipeline'
				description: 'Tensor summary, SVD spectrum, autograd gradcheck, and FLOP estimator'
				nodes:       [
					PipelineNode{
						id:     'tensor_sum'
						label:  'Tensor Distribution'
						domain: 'vtl'
						kernel: 'vtl.tensor_summary'
						x:      48
						y:      48
						params: {
							'shape':  '2,3'
							'values': '1.0,2.5,3.5,4.0,5.5,6.0'
						}
					},
					PipelineNode{
						id:     'tensor_svd'
						label:  'Singular Value Spectrum'
						domain: 'vtl'
						kernel: 'vtl.tensor_svd'
						x:      340
						y:      48
					},
					PipelineNode{
						id:     'autograd_chk'
						label:  'Autograd GradCheck'
						domain: 'vtl'
						kernel: 'vtl.autograd_check'
						x:      48
						y:      220
					},
					PipelineNode{
						id:     'layer_flops'
						label:  'Layer FLOP Budget'
						domain: 'vtl'
						kernel: 'vtl.layer_flops'
						x:      340
						y:      220
					},
				]
			}
		},
		WorkflowTemplate{
			id:          'tpl-vdl-dataframe-sketches'
			domain:      'vdl'
			title:       'VDL DataFrame Query & Streaming Sketches'
			description: 'Run lazy CSV group-by aggregations alongside HyperLogLog cardinality and SpaceSaving top-K sketches.'
			ui_uri:      'ui://vlang-science/vdl'
			pipeline:    VisualPipeline{
				id:          'tpl-vdl-dataframe-sketches'
				title:       'VDL Data Engineering Pipeline'
				description: 'LazyFrame aggregation and streaming sketches'
				nodes:       [
					PipelineNode{
						id:     'csv_query'
						label:  'LazyFrame GroupBy'
						domain: 'vdl'
						kernel: 'vdl.frame_query'
						x:      48
						y:      48
					},
					PipelineNode{
						id:     'sketch_prof'
						label:  'HyperLogLog + Top-K'
						domain: 'vdl'
						kernel: 'vdl.sketches_profile'
						x:      340
						y:      48
					},
				]
			}
		},
		WorkflowTemplate{
			id:          'tpl-vql-quantum-qec'
			domain:      'vql'
			title:       'VQL Quantum Circuits, QASM 3 & Steane QEC'
			description: 'Simulate Bloch and GHZ states, statically analyze OpenQASM 3, decode Steane [[7,1,3]] syndromes, and measure GHZ entanglement.'
			ui_uri:      'ui://vlang-science/vql'
			pipeline:    VisualPipeline{
				id:          'tpl-vql-quantum-qec'
				title:       'VQL Quantum & QEC Workbench'
				description: 'Bloch sphere, GHZ probabilities, QASM 3 analysis, and Steane QEC'
				nodes:       [
					PipelineNode{
						id:     'bloch'
						label:  'Bloch Sphere State'
						domain: 'vql'
						kernel: 'vql.bloch_circuit'
						x:      48
						y:      48
					},
					PipelineNode{
						id:     'ghz_sim'
						label:  '3-Qubit GHZ Sim'
						domain: 'vql'
						kernel: 'vql.statevector_sim'
						x:      340
						y:      48
					},
					PipelineNode{
						id:     'qasm3'
						label:  'OpenQASM 3 Unroll'
						domain: 'vql'
						kernel: 'vql.qasm3_analyze'
						x:      48
						y:      220
					},
					PipelineNode{
						id:     'steane_qec'
						label:  'Steane [[7,1,3]] QEC'
						domain: 'vql'
						kernel: 'vql.qec_steane'
						x:      340
						y:      220
					},
				]
			}
		},
		WorkflowTemplate{
			id:          'tpl-vpqc-audit-selftest'
			domain:      'vpqc'
			title:       'VPQC FIPS 203/204/205 & NIST IR 8547 Audit'
			description: 'Run zero-secret ML-KEM-768 parameter verification and scan source text for quantum-vulnerable cryptographic primitives.'
			ui_uri:      'ui://vlang-science/vpqc'
			pipeline:    VisualPipeline{
				id:          'tpl-vpqc-audit-selftest'
				title:       'VPQC Post-Quantum Readiness Pipeline'
				description: 'Zero-secret FIPS 203/204/205 self-test and NIST IR 8547 audit'
				nodes:       [
					PipelineNode{
						id:     'pqc_params'
						label:  'ML-KEM-768 Self-Test'
						domain: 'vpqc'
						kernel: 'vpqc.selftest_params'
						x:      48
						y:      48
					},
					PipelineNode{
						id:     'pqc_audit'
						label:  'NIST IR 8547 Audit'
						domain: 'vpqc'
						kernel: 'vpqc.migration_audit'
						x:      340
						y:      48
					},
				]
			}
		},
		WorkflowTemplate{
			id:          'tpl-llama-gguf-budget'
			domain:      'llama'
			title:       'llama.v Quantization & KV-Cache Lab'
			description: 'Compare local GGUF model weight sizes, GQA KV-cache memory budgets, and context scaling across quantization formats.'
			ui_uri:      'ui://vlang-science/llm'
			pipeline:    VisualPipeline{
				id:          'tpl-llama-gguf-budget'
				title:       'llama.v Local LLM Memory Lab'
				description: 'Weights and KV-cache budget across quantization formats'
				nodes:       [
					PipelineNode{
						id:     'budget_q4'
						label:  '8B Q4_K_M @ 8K ctx'
						domain: 'llama'
						kernel: 'llama.memory_budget'
						x:      48
						y:      48
					},
					PipelineNode{
						id:     'budget_q8'
						label:  '8B Q8_0 @ 16K ctx'
						domain: 'llama'
						kernel: 'llama.memory_budget'
						x:      340
						y:      48
						params: {
							'args_json': '{"params_billions":8.0,"quant":"q8_0","n_layers":32,"n_kv_heads":8,"head_dim":128,"context_length":16384,"batch_size":1,"kv_dtype":"f16"}'
						}
					},
				]
			}
		},
		WorkflowTemplate{
			id:          'tpl-langchainv-rag-evals'
			domain:      'langchainv'
			title:       'LangChainV Prompts, LSH Dedup & Eval Traces'
			description: 'Render redacted prompts, deduplicate corpus documents with MinHash/SimHash LSH, and grade agent trajectories.'
			ui_uri:      'ui://vlang-science/langchain'
			pipeline:    VisualPipeline{
				id:          'tpl-langchainv-rag-evals'
				title:       'LangChainV AI Agent & RAG Pipeline'
				description: 'Prompt rendering, LSH deduplication, and OTLP eval grading'
				nodes:       [
					PipelineNode{
						id:     'prompt_tpl'
						label:  'Redacted Prompt'
						domain: 'langchainv'
						kernel: 'langchainv.prompt_render'
						x:      48
						y:      48
					},
					PipelineNode{
						id:     'lsh_dedup'
						label:  'LSH MinHash Dedup'
						domain: 'langchainv'
						kernel: 'langchainv.lsh_dedup'
						x:      340
						y:      48
					},
					PipelineNode{
						id:     'eval_trace'
						label:  'Agent Eval & OTLP'
						domain: 'langchainv'
						kernel: 'langchainv.eval_trace'
						x:      630
						y:      48
					},
				]
			}
		},
		WorkflowTemplate{
			id:          'tpl-vsciml-pinn-sindy'
			domain:      'vsciml'
			title:       'VSciML PINNs, Neural ODE & Bayesian UQ'
			description: 'Train a 1D Poisson PINN, compute Neural ODE adjoint sensitivities, and fit Bayesian Laplace uncertainty intervals.'
			ui_uri:      'ui://vlang-science/vsciml'
			pipeline:    VisualPipeline{
				id:          'tpl-vsciml-pinn-sindy'
				title:       'VSciML Scientific ML Pipeline'
				description: 'Physics-Informed Neural Networks, Neural ODE, and Laplace UQ'
				nodes:       [
					PipelineNode{
						id:     'pinn_1d'
						label:  '1D Poisson PINN'
						domain: 'vsciml'
						kernel: 'vsciml.pinn_poisson'
						x:      48
						y:      48
						params: {
							'epochs':        '60'
							'n_collocation': '13'
						}
					},
					PipelineNode{
						id:     'neural_ode'
						label:  'Neural ODE Adjoint'
						domain: 'vsciml'
						kernel: 'vsciml.pinn_heat'
						x:      340
						y:      48
					},
					PipelineNode{
						id:     'laplace_uq'
						label:  'Bayesian Laplace UQ'
						domain: 'vsciml'
						kernel: 'vsciml.sindy_uq'
						x:      630
						y:      48
					},
				]
			}
		},
		WorkflowTemplate{
			id:          'tpl-vsim-robotics-safety'
			domain:      'vsim'
			title:       'VSim Simulation-Only LQR & Robotics Control'
			description: 'Stabilize CartPole with discrete LQR + SafetyLimits verification certificate and simulate DoublePendulum dynamics.'
			ui_uri:      'ui://vlang-science/vsim'
			pipeline:    VisualPipeline{
				id:          'tpl-vsim-robotics-safety'
				title:       'VSim Robotics & Control Sandbox'
				description: 'Simulation-only CartPole LQR and DoublePendulum dynamics'
				nodes:       [
					PipelineNode{
						id:     'cartpole_lqr'
						label:  'CartPole LQR + Cert'
						domain: 'vsim'
						kernel: 'vsim.cartpole_lqr'
						x:      48
						y:      48
						params: {
							'steps': '80'
						}
					},
					PipelineNode{
						id:     'double_pend'
						label:  'Double Pendulum Sim'
						domain: 'vsim'
						kernel: 'vsim.robotics_mpc_rl'
						x:      340
						y:      48
					},
				]
			}
		},
		WorkflowTemplate{
			id:          'tpl-studio-full-stack'
			domain:      'studio'
			title:       'Full-Stack 10-Domain Studio Showcase'
			description: 'Cross-domain reactive pipeline uniting VSL ODE, VDL Sketches, VQL Steane QEC, VPQC Audit, llama.v Budget, VSim LQR, and Science-MCP.'
			ui_uri:      'ui://vlang-science/workbench'
			pipeline:    VisualPipeline{
				id:          'tpl-studio-full-stack'
				title:       'Vlang Science Multi-Domain Showcase'
				description: 'End-to-end parallel DAG across scientific computing, quantum, PQC, AI, and robotics'
				nodes:       [
					PipelineNode{
						id:     'overview'
						label:  'Workbench Brief'
						domain: 'docs'
						kernel: 'markdown.render'
						x:      48
						y:      48
						source: '## Full-Stack Vlang Science Showcase\n\nAll independent branches run concurrently via `sync.with_task_group` under hard `SandboxPolicy`.'
					},
					PipelineNode{
						id:     'ode_sim'
						label:  'VSL Harmonic ODE'
						domain: 'vsl'
						kernel: 'vsl.ode_harmonic'
						x:      48
						y:      220
						params: {
							'omega':   '2.4'
							'damping': '0.18'
							'steps':   '32'
							't_end':   '5.0'
						}
					},
					PipelineNode{
						id:     'ode_stats'
						label:  'VSL Stats'
						domain: 'vsl'
						kernel: 'vsl.stats_summary'
						x:      340
						y:      220
						params: {
							'upstream_cell': 'ode_sim'
						}
					},
					PipelineNode{
						id:     'qec_steane'
						label:  'VQL Steane QEC'
						domain: 'vql'
						kernel: 'vql.qec_steane'
						x:      340
						y:      48
					},
					PipelineNode{
						id:     'pqc_audit'
						label:  'VPQC Audit'
						domain: 'vpqc'
						kernel: 'vpqc.migration_audit'
						x:      630
						y:      48
					},
					PipelineNode{
						id:     'mcp_check'
						label:  'Science-MCP Check'
						domain: 'mcp'
						kernel: 'mcp.tool_run'
						x:      630
						y:      220
						params: {
							'tool': 'ecosystem_version_check'
						}
					},
				]
				edges:       [
					PipelineEdge{
						id:        'e_ode_stats'
						from_node: 'ode_sim'
						to_node:   'ode_stats'
					},
				]
			}
		},
	]
}
