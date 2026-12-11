module main

import studio.core

fn main() {
	mut nb := core.new_notebook(
		id:          'reactive-science-01'
		title:       'Cross-Ecosystem Reactive Science Notebook'
		description: 'Sandboxed DAG spanning VSL, VTL, VDL, VSciML, and VSim'
	) or { panic(err) }

	nb.add_cell(core.Cell{
		id:     'ode_sim'
		title:  'Damped Harmonic Oscillator (VSL RK45)'
		kind:   .vsl_ode
		kernel: 'vsl.ode_harmonic'
		params: {
			'omega':   '2.5'
			'damping': '0.2'
			'steps':   '30'
		}
	}) or { panic(err) }

	nb.add_cell(core.Cell{
		id:         'ode_stats'
		title:      'Trajectory Summary (VSL Stats)'
		kind:       .vsl_stats
		kernel:     'vsl.stats_summary'
		depends_on: ['ode_sim']
		params:     {
			'upstream_cell': 'ode_sim'
		}
	}) or { panic(err) }

	nb.add_cell(core.Cell{
		id:     'tensor_check'
		title:  'Tensor Distribution (VTL)'
		kind:   .vtl_tensor
		kernel: 'vtl.tensor_summary'
		params: {
			'shape':  '2,4'
			'values': '0.5,1.2,1.8,2.1,2.9,3.4,4.0,4.8'
		}
	}) or { panic(err) }

	nb.add_cell(core.Cell{
		id:     'frame_agg'
		title:  'Lazy Columnar Query (VDL)'
		kind:   .vdl_query
		kernel: 'vdl.frame_query'
	}) or { panic(err) }

	nb.add_cell(core.Cell{
		id:     'pinn_1d'
		title:  '1D Poisson PINN (VSciML)'
		kind:   .vsciml_pinn
		kernel: 'vsciml.pinn_poisson'
		params: {
			'epochs':        '60'
			'n_collocation': '15'
		}
	}) or { panic(err) }

	nb.add_cell(core.Cell{
		id:     'cartpole'
		title:  'Simulation-Only CartPole LQR (VSim)'
		kind:   .vsim_cartpole
		kernel: 'vsim.cartpole_lqr'
		params: {
			'steps': '80'
		}
	}) or { panic(err) }

	s1 := core.run_notebook(mut nb, true) or { panic(err) }
	println('Initial run executed ${s1.executed_cells.len} cells in ${s1.total_ms:.2f} ms')

	// Update upstream ODE cell: only `ode_sim` and `ode_stats` re-run
	nb.update_cell('ode_sim', {
		'omega':   '3.5'
		'damping': '0.1'
		'steps':   '30'
	}, '') or { panic(err) }
	s2 := core.run_notebook(mut nb, true) or { panic(err) }
	println('Incremental rerun executed ${s2.executed_cells} (skipped ${s2.skipped_cells.len} clean cells)')
	println(nb.dag_summary())
}
