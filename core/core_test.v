module core

fn test_sandbox_policy_blocks_unsafe_flags() {
	if _ := validate_policy(SandboxPolicy{
		allow_shell: true
	})
	{
		assert false, 'expected allow_shell=true to be rejected'
	}
	if _ := validate_policy(SandboxPolicy{
		allow_network: true
	})
	{
		assert false, 'expected allow_network=true to be rejected'
	}
	if _ := validate_policy(SandboxPolicy{
		allow_arbitrary_codegen: true
	})
	{
		assert false, 'expected allow_arbitrary_codegen=true to be rejected'
	}
	if _ := validate_policy(SandboxPolicy{
		max_cells: 999
	})
	{
		assert false, 'expected max_cells > 256 to be rejected'
	}
}

fn test_sandbox_rejects_shell_codegen_network_and_traversal_requests() {
	policy := default_sandbox_policy()
	for bad_kernel in ['shell', 'os.system', 'v_run', 'eval', 'unknown.kernel'] {
		cell := Cell{
			id:     'bad'
			kind:   .markdown
			kernel: bad_kernel
		}
		if _ := execute_cell(cell, map[string]CellOutput{}, policy) {
			assert false, 'expected bad kernel `${bad_kernel}` to fail'
		}
	}

	if _ := validate_kernel_request(policy, 'vsl.stats_summary', 1, {
		'values': '$(rm -rf /)'
	}, '')
	{
		assert false, 'expected shell subshell token to be rejected'
	}
	if _ := validate_kernel_request(policy, 'vdl.frame_query', 1, {
		'path': '../../etc/passwd'
	}, '')
	{
		assert false, 'expected path traversal to be rejected'
	}
	if _ := validate_kernel_request(policy, 'vsl.stats_summary', 1, {
		'url': 'https://evil.example/payload'
	}, '')
	{
		assert false, 'expected network URL to be rejected'
	}
}

fn test_dag_cycle_rejection_and_missing_dep() {
	mut nb := new_notebook(id: 'dag-test') or { panic(err) }
	nb.add_cell(Cell{
		id:     'a'
		kind:   .markdown
		kernel: 'markdown.render'
		source: '# Root'
	}) or { panic(err) }

	// Self-loop must fail
	if _ := nb.add_cell(Cell{
		id:         'self_loop'
		kind:       .markdown
		kernel:     'markdown.render'
		depends_on: ['self_loop']
	})
	{
		assert false, 'expected self-loop cycle to be rejected'
	}

	// Missing dependency must fail
	if _ := nb.add_cell(Cell{
		id:         'missing_dep'
		kind:       .markdown
		kernel:     'markdown.render'
		depends_on: ['nonexistent']
	})
	{
		assert false, 'expected missing dependency to be rejected'
	}

	// Explicit cycle injected directly must be rejected by topological_order & serializer
	nb.cells << Cell{
		id:         'b'
		kind:       .markdown
		kernel:     'markdown.render'
		depends_on: ['c']
	}
	nb.cells << Cell{
		id:         'c'
		kind:       .markdown
		kernel:     'markdown.render'
		depends_on: ['b']
	}
	if _ := nb.topological_order() {
		assert false, 'expected 2-node cycle to fail topological_order'
	}
}

fn test_reactive_dirty_invalidation_and_vnb_json_determinism() {
	mut nb := new_notebook(id: 'reactive-01') or { panic(err) }
	nb.add_cell(Cell{
		id:     'ode'
		title:  'Harmonic ODE'
		kind:   .vsl_ode
		kernel: 'vsl.ode_harmonic'
		params: {
			'omega': '2.0'
			'steps': '20'
		}
	}) or { panic(err) }
	nb.add_cell(Cell{
		id:         'stats'
		title:      'ODE Trajectory Stats'
		kind:       .vsl_stats
		kernel:     'vsl.stats_summary'
		depends_on: ['ode']
		params:     {
			'upstream_cell': 'ode'
		}
	}) or { panic(err) }
	nb.add_cell(Cell{
		id:         'plot'
		title:      'ODE Plot'
		kind:       .viz_plot
		kernel:     'viz.line_plot'
		depends_on: ['ode']
		params:     {
			'upstream_cell': 'ode'
		}
	}) or { panic(err) }
	nb.add_cell(Cell{
		id:     'independent'
		title:  'Independent QEC'
		kind:   .vql_qec
		kernel: 'vql.qec_steane'
		params: {
			'qubit': '2'
			'pauli': 'z'
		}
	}) or { panic(err) }

	sum1 := run_notebook(mut nb, true) or { panic(err) }
	assert sum1.executed_cells == ['ode', 'stats', 'plot', 'independent']

	// Mutating `ode` marks `ode`, `stats`, and `plot` dirty, leaving `independent` executed
	nb.update_cell('ode', {
		'omega': '3.0'
		'steps': '20'
	}, '') or { panic(err) }
	dirty := nb.dirty_cells() or { panic(err) }
	assert dirty == ['ode', 'stats', 'plot']

	sum2 := run_notebook(mut nb, true) or { panic(err) }
	assert sum2.executed_cells == ['ode', 'stats', 'plot']
	assert sum2.skipped_cells == ['independent']

	// Deterministic .vnb.json round-trip: deserialization forces .dirty & clears outputs; re-execution yields identical digests
	j1 := nb.to_vnb_json()
	mut nb2 := notebook_from_vnb_json(j1) or { panic(err) }
	j2 := nb2.to_vnb_json()
	nb3 := notebook_from_vnb_json(j2) or { panic(err) }
	assert j2 == nb3.to_vnb_json()
	run_notebook(mut nb2, true) or { panic(err) }
	for i in 0 .. nb.cells.len {
		assert nb2.cells[i].output.digest_sha256 == nb.cells[i].output.digest_sha256
	}

	// Tampered .vnb.json enabling shell must be rejected
	tampered := j1.replace('"allow_shell": false', '"allow_shell": true')
	assert tampered != j1
	if _ := notebook_from_vnb_json(tampered) {
		assert false, 'expected tampered allow_shell=true JSON to be rejected'
	}
}

fn test_all_ecosystem_typed_kernels_end_to_end() {
	mut nb := new_notebook(id: 'ecosystem-slice') or { panic(err) }
	nb.add_cell(Cell{
		id:     'c_vsl_stats'
		kind:   .vsl_stats
		kernel: 'vsl.stats_summary'
		params: {
			'values': '2.0,4.0,6.0,8.0'
		}
	}) or { panic(err) }
	nb.add_cell(Cell{
		id:     'c_vtl'
		kind:   .vtl_tensor
		kernel: 'vtl.tensor_summary'
		params: {
			'shape':  '2,3'
			'values': '1.0,2.0,3.0,4.0,5.0,6.0'
		}
	}) or { panic(err) }
	nb.add_cell(Cell{
		id:     'c_vql_bloch'
		kind:   .vql_bloch
		kernel: 'vql.bloch_circuit'
		params: {
			'theta': '1.5707963'
			'phi':   '0.0'
		}
	}) or { panic(err) }
	nb.add_cell(Cell{
		id:     'c_vql_qec'
		kind:   .vql_qec
		kernel: 'vql.qec_steane'
		params: {
			'qubit': '3'
			'pauli': 'y'
		}
	}) or { panic(err) }
	nb.add_cell(Cell{
		id:     'c_vdl'
		kind:   .vdl_query
		kernel: 'vdl.frame_query'
	}) or { panic(err) }
	nb.add_cell(Cell{
		id:     'c_vsciml'
		kind:   .vsciml_pinn
		kernel: 'vsciml.pinn_poisson'
		params: {
			'epochs':        '40'
			'n_collocation': '11'
		}
	}) or { panic(err) }
	nb.add_cell(Cell{
		id:     'c_vsim'
		kind:   .vsim_cartpole
		kernel: 'vsim.cartpole_lqr'
		params: {
			'steps': '60'
		}
	}) or { panic(err) }

	summary := run_notebook(mut nb, false) or { panic(err) }
	assert summary.executed_cells.len == 7
	for c in nb.cells {
		assert c.status == .executed
		assert c.output.digest_sha256.len == 64
		assert c.output.byte_len > 0
	}
}

fn test_untrusted_vnb_json_clears_precomputed_output_and_forces_dirty() {
	mut nb := new_notebook(id: 'untrusted-load') or { panic(err) }
	nb.add_cell(Cell{
		id:     'stats'
		kind:   .vsl_stats
		kernel: 'vsl.stats_summary'
		params: {
			'values': '1.0,2.0,3.0'
		}
	}) or { panic(err) }
	run_notebook(mut nb, false) or { panic(err) }

	// Craft untrusted .vnb.json claiming status="executed" with XSS payload in output.svg
	base_json := nb.to_vnb_json()
	assert base_json.contains('"status": "executed"')
	injected := base_json.replace('"svg": ""', '"svg": "<svg onload=alert(1)><script>alert(1)</script></svg>"')
	assert injected != base_json

	loaded := notebook_from_vnb_json(injected) or { panic(err) }
	assert loaded.cells.len == 1
	assert loaded.cells[0].status == .dirty
	assert loaded.cells[0].output.svg == ''
	assert loaded.cells[0].output.text == ''
	assert loaded.cells[0].output.digest_sha256 == ''
}

fn test_cell_output_lru_cache_and_secret_param_redaction() {
	mut out_cache := new_cell_output_cache(4) or { panic(err) }
	mut nb := new_notebook(id: 'cache-test') or { panic(err) }
	nb.add_cell(Cell{
		id:     'stats'
		kind:   .vsl_stats
		kernel: 'vsl.stats_summary'
		params: {
			'values': '1.0,2.0,3.0,4.0'
		}
	}) or { panic(err) }

	sum1 := run_notebook_cached(mut nb, false, mut out_cache) or { panic(err) }
	assert sum1.executed_cells == ['stats']
	assert out_cache.len() == 1
	assert out_cache.stats().misses == 1
	assert out_cache.stats().hits == 0

	// Force re-run with only_dirty=false; deterministic cache hit avoids re-execution.
	sum2 := run_notebook_cached(mut nb, false, mut out_cache) or { panic(err) }
	assert sum2.executed_cells.len == 0
	assert sum2.skipped_cells == ['stats']
	assert out_cache.stats().hits == 1

	// Secret redaction via x.secret
	wrapped := wrap_sensitive_value('sk-studio-secret-999')
	assert '${wrapped}' == '[REDACTED]'
	assert is_sensitive_param_key('provider_api_key')
	assert !is_sensitive_param_key('omega')
	redacted := redact_sensitive_params({
		'api_key': 'sk-secret-value'
		'omega':   '2.5'
	})
	assert redacted['api_key'] == '[REDACTED]'
	assert redacted['omega'] == '2.5'
}

fn test_parallel_dag_scheduler_progress_and_cancellation() {
	mut nb := new_notebook(id: 'parallel-dag') or { panic(err) }
	nb.add_cell(Cell{
		id:     'a'
		kind:   .vsl_stats
		kernel: 'vsl.stats_summary'
		params: {
			'values': '1,2,3,4'
		}
	}) or { panic(err) }
	nb.add_cell(Cell{
		id:     'b'
		kind:   .vql_qec
		kernel: 'vql.qec_steane'
		params: {
			'qubit': '2'
			'pauli': 'x'
		}
	}) or { panic(err) }
	nb.add_cell(Cell{
		id:         'c'
		kind:       .markdown
		kernel:     'markdown.render'
		depends_on: ['a', 'b']
		source:     'Joined wave'
	}) or { panic(err) }

	waves := dag_levels(nb) or { panic(err) }
	assert waves.len == 2
	assert waves[0] == ['a', 'b']
	assert waves[1] == ['c']

	mut seen_events := []string{}
	mut seen_ptr := &seen_events
	sum := run_notebook_parallel(mut nb,
		only_dirty:  false
		on_progress: fn [mut seen_ptr] (ev ProgressEvent) {
			seen_ptr << '${ev.cell_id}:${ev.status}'
		}
	) or { panic(err) }
	assert sum.executed_cells.len == 3
	assert seen_events.len >= 3

	// Cancelled token stops execution before running
	mut token := new_cancellation_token()
	token.cancel()
	if _ := run_notebook_parallel(mut nb, only_dirty: false, cancel: token) {
		assert false, 'expected cancelled run_notebook_parallel to error'
	}
}

fn test_crdt_cell_text_buffer_convergence_and_notebook_sync() {
	mut nb := new_notebook(id: 'crdt-nb') or { panic(err) }
	nb.add_cell(Cell{
		id:     'notes'
		kind:   .markdown
		kernel: 'markdown.render'
		source: 'Hello'
	}) or { panic(err) }

	mut peer_a := new_cell_text_buffer('notes', 'peer-a', 'Hello') or { panic(err) }
	mut peer_b := new_cell_text_buffer('notes', 'peer-b', '') or { panic(err) }
	peer_b.merge(&peer_a) or { panic(err) }
	assert peer_b.text() == 'Hello'

	peer_a.insert(peer_a.len(), ' Studio') or { panic(err) }
	peer_b.insert(peer_b.len(), '!') or { panic(err) }
	peer_a.merge(&peer_b) or { panic(err) }
	peer_b.merge(&peer_a) or { panic(err) }
	assert peer_a.text() == peer_b.text()
	assert peer_a.text().contains('Hello')
	assert peer_a.text().contains('Studio')
	assert peer_a.text().contains('!')

	peer_a.sync_to_notebook(mut nb) or { panic(err) }
	assert nb.cells[0].source == peer_a.text()
	assert nb.cells[0].status == .dirty
}

fn test_extended_36_kernels_across_all_10_domains() {
	all := registered_kernels()
	assert all.len >= 36

	mut nb := new_notebook(id: 'ten-domains') or { panic(err) }
	sample_kernels := [
		'vsl.linear_solve',
		'vsl.fft_spectrum',
		'vsl.roots_integrate',
		'vsl.ml_pca_kmeans',
		'vtl.tensor_svd',
		'vtl.autograd_check',
		'vtl.layer_flops',
		'vdl.filter_aggregate',
		'vdl.sketches_profile',
		'vql.statevector_sim',
		'vql.qasm3_analyze',
		'vql.qec_decoder_bench',
		'vql.vqe_qaoa',
		'vpqc.selftest_params',
		'vpqc.migration_audit',
		'llama.memory_budget',
		'langchainv.prompt_render',
		'langchainv.lsh_dedup',
		'langchainv.eval_trace',
		'vsciml.pinn_heat',
		'vsciml.sindy_uq',
		'vsim.robotics_mpc_rl',
		'mcp.tool_run',
	]
	for idx, k in sample_kernels {
		kind := cell_kind_from_kernel(k) or { panic(err) }
		nb.add_cell(Cell{
			id:     'k_${idx}'
			title:  k
			kind:   kind
			kernel: k
		}) or { panic(err) }
	}
	res := run_notebook_parallel(mut nb, only_dirty: false) or { panic(err) }
	assert res.executed_cells.len == sample_kernels.len
	for c in nb.cells {
		assert c.status == .executed
		assert c.output.json_payload.len > 0
		if c.kernel == 'vpqc.selftest_params' {
			assert !c.output.json_payload.contains('private_key_bytes')
		}
		if c.kernel == 'vsim.robotics_mpc_rl' {
			assert c.output.metrics['simulation_only'] == 1.0
		}
	}
}

fn test_visual_pipeline_templates_and_ipynb_roundtrip() {
	templates := starter_templates()
	assert templates.len == 10

	policy := default_sandbox_policy()
	mut p := templates[0].pipeline
	exec_res := execute_pipeline(mut p, policy) or { panic(err) }
	assert exec_res.order.len == p.nodes.len
	assert exec_res.summary.executed_cells.len == p.nodes.len

	nb := pipeline_to_notebook(p, policy) or { panic(err) }
	p_back := notebook_to_pipeline(nb)
	assert p_back.nodes.len == nb.cells.len
	assert p_back.edges.len == 1

	// Cycle detection in visual pipeline
	bad_pipe := VisualPipeline{
		id:    'bad'
		title: 'Cycle'
		nodes: [
			PipelineNode{
				id:     'n1'
				kernel: 'markdown.render'
			},
			PipelineNode{
				id:     'n2'
				kernel: 'markdown.render'
			},
		]
		edges: [
			PipelineEdge{
				id:        'e1'
				from_node: 'n1'
				to_node:   'n2'
			},
			PipelineEdge{
				id:        'e2'
				from_node: 'n2'
				to_node:   'n1'
			},
		]
	}
	if _ := validate_pipeline(bad_pipe, policy) {
		assert false, 'expected cyclic pipeline to be rejected'
	}

	// Bidirectional .ipynb roundtrip
	mut nb_exec := nb
	run_notebook(mut nb_exec, false) or { panic(err) }
	ipynb_raw := notebook_to_ipynb(nb_exec)
	assert ipynb_raw.contains('"nbformat": 4')
	assert ipynb_raw.contains('vsl.ode_harmonic')

	imported := notebook_from_ipynb(ipynb_raw, policy) or { panic(err) }
	assert imported.cells.len == nb_exec.cells.len
	assert imported.cells[0].kernel == 'vsl.ode_harmonic'

	// Foreign arbitrary code cell in .ipynb must downgrade to read-only markdown
	foreign_ipynb := '{"nbformat":4,"nbformat_minor":5,"metadata":{},"cells":[{"cell_type":"code","metadata":{},"source":["import os; print(1)"]}]}'
	safe_nb := notebook_from_ipynb(foreign_ipynb, policy) or { panic(err) }
	assert safe_nb.cells.len == 1
	assert safe_nb.cells[0].kernel == 'markdown.render'
	assert safe_nb.cells[0].source.contains('read-only')
}
