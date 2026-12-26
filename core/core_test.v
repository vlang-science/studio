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
