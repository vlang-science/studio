module core

import crypto.sha256
import json2
import math
import strconv
import time
import studio.viz
import vdl.frame
import vdl.io.codecs as vdlio
import vdl.lazy
import vql.core as qcore
import vql.qec
import vql.sim as qsim
import vsciml.pinn
import vsim.control
import vsim.physics
import vsim.safety
import vsl.la
import vsl.ode
import vsl.stats as vslstats
import vtl

// KernelDescriptor describes a registered deterministic typed Studio kernel.
pub struct KernelDescriptor {
pub:
	id          string
	domain      string
	description string
}

// ExecutionSummary summarizes a topological notebook run.
pub struct ExecutionSummary {
pub:
	executed_cells []string
	skipped_cells  []string
	total_ms       f64
}

// registered_kernels returns the complete list of 36 deterministic sandboxed kernels across all 10 Vlang Science domains.
pub fn registered_kernels() []KernelDescriptor {
	mut base := [
		KernelDescriptor{
			id:          'markdown.render'
			domain:      'docs'
			description: 'Renders declarative Markdown cell prose without code execution'
		},
		KernelDescriptor{
			id:          'vsl.stats_summary'
			domain:      'vsl'
			description: 'Computes stable descriptive statistics via vsl.stats.summarize_with_policy'
		},
		KernelDescriptor{
			id:          'vsl.ode_harmonic'
			domain:      'vsl'
			description: 'Integrates a damped harmonic oscillator via vsl.ode.solve_rk45'
		},
		KernelDescriptor{
			id:          'vtl.tensor_summary'
			domain:      'vtl'
			description: 'Builds a CPU vtl.Tensor[f64], computes summary moments, and renders a tensor SVG'
		},
		KernelDescriptor{
			id:          'vql.bloch_circuit'
			domain:      'vql'
			description: 'Simulates a single-qubit circuit in vql.sim and renders a Bloch sphere SVG'
		},
		KernelDescriptor{
			id:          'vql.qec_steane'
			domain:      'vql'
			description: 'Extracts and decodes Steane [[7,1,3]] syndrome via vql.qec and renders QEC SVG'
		},
		KernelDescriptor{
			id:          'vdl.frame_query'
			domain:      'vdl'
			description: 'Parses bounded inline CSV via vdl.io.codecs and runs a lazy group_by query'
		},
		KernelDescriptor{
			id:          'vsciml.pinn_poisson'
			domain:      'vsciml'
			description: 'Solves 1D Poisson PDE via vsciml.pinn.solve_poisson_1d and plots exact vs predicted'
		},
		KernelDescriptor{
			id:          'vsim.cartpole_lqr'
			domain:      'vsim'
			description: 'Runs simulation-only CartPole LQR with SafetyLimits envelope verification'
		},
		KernelDescriptor{
			id:          'viz.line_plot'
			domain:      'viz'
			description: 'Renders a WCAG 2.2 AA SVG line plot from series params or upstream output'
		},
		KernelDescriptor{
			id:          'viz.pqc_risk'
			domain:      'viz'
			description: 'Renders a read-only PQC migration risk summary SVG from vpqc.migration JSON'
		},
		KernelDescriptor{
			id:          'viz.ai_trace'
			domain:      'viz'
			description: 'Renders a WCAG 2.2 AA AI agent/eval trace timeline SVG'
		},
	]
	base << extended_kernel_descriptors()
	return base
}

fn is_registered_kernel(id string) bool {
	for desc in registered_kernels() {
		if desc.id == id {
			return true
		}
	}
	return false
}

fn parse_csv_f64_list(raw string, max_items int) ![]f64 {
	parts := raw.split(',')
	if parts.len == 0 || parts.len > max_items {
		return error('kernel: numeric list length ${parts.len} out of bounds [1, ${max_items}]')
	}
	mut out := []f64{cap: parts.len}
	for p in parts {
		trimmed := p.trim_space()
		if trimmed.len == 0 {
			continue
		}
		v := strconv.atof64(trimmed) or {
			return error('kernel: invalid f64 value `${trimmed}`')
		}
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('kernel: non-finite number is not permitted')
		}
		out << v
	}
	if out.len == 0 {
		return error('kernel: numeric list must contain at least one finite value')
	}
	return out
}

fn parse_csv_int_list(raw string, max_items int) ![]int {
	parts := raw.split(',')
	if parts.len == 0 || parts.len > max_items {
		return error('kernel: int list length ${parts.len} out of bounds [1, ${max_items}]')
	}
	mut out := []int{cap: parts.len}
	for p in parts {
		trimmed := p.trim_space()
		if trimmed.len == 0 {
			continue
		}
		v := strconv.atoi(trimmed) or {
			return error('kernel: invalid integer `${trimmed}`')
		}
		out << v
	}
	if out.len == 0 {
		return error('kernel: integer list must not be empty')
	}
	return out
}

fn finalize_output(mut out CellOutput, policy SandboxPolicy) !CellOutput {
	total_bytes := out.text.len + out.json_payload.len + out.svg.len
	if total_bytes > policy.max_output_bytes {
		return error('sandbox: cell output size ${total_bytes} bytes exceeds policy.max_output_bytes (${policy.max_output_bytes})')
	}
	out.byte_len = total_bytes
	out.metrics = sorted_f64_map(out.metrics)
	out.digest_sha256 = sha256.hexhash('${out.mime}|${out.text}|${out.json_payload}|${out.svg}')
	return out
}

struct SeriesPayloadDto {
	xs []f64
	ys []f64
}

// execute_cell executes a single cell strictly inside `SandboxPolicy` using only registered typed kernels.
pub fn execute_cell(cell Cell, upstream map[string]CellOutput, policy SandboxPolicy) !CellOutput {
	validate_kernel_request(policy, cell.kernel, 1, cell.params, cell.source)!
	if !is_registered_kernel(cell.kernel) {
		return error('sandbox: unregistered kernel `${cell.kernel}`')
	}
	sw := time.new_stopwatch()
	mut out := match cell.kernel {
		'markdown.render' { run_markdown_kernel(cell) }
		'vsl.stats_summary' { run_vsl_stats_kernel(cell, upstream)! }
		'vsl.ode_harmonic' { run_vsl_ode_kernel(cell)! }
		'vtl.tensor_summary' { run_vtl_tensor_kernel(cell)! }
		'vql.bloch_circuit' { run_vql_bloch_kernel(cell)! }
		'vql.qec_steane' { run_vql_qec_kernel(cell)! }
		'vdl.frame_query' { run_vdl_query_kernel(cell)! }
		'vsciml.pinn_poisson' { run_vsciml_pinn_kernel(cell)! }
		'vsim.cartpole_lqr' { run_vsim_cartpole_kernel(cell)! }
		'viz.line_plot' { run_viz_line_plot_kernel(cell, upstream)! }
		'viz.pqc_risk' { run_viz_pqc_kernel(cell)! }
		'viz.ai_trace' { run_viz_trace_kernel(cell)! }
		else { dispatch_extended_kernel(cell)! }
	}
	elapsed_ms := f64(sw.elapsed().microseconds()) / 1000.0
	if elapsed_ms > f64(policy.timeout_ms) {
		return error('sandbox: cell `${cell.id}` exceeded timeout_ms (${elapsed_ms:.2f} > ${policy.timeout_ms})')
	}
	out.exec_ms = elapsed_ms
	return finalize_output(mut out, policy)
}

// run_notebook executes dirty (or all) cells in topological order under `SandboxPolicy`.
pub fn run_notebook(mut nb Notebook, only_dirty bool) !ExecutionSummary {
	validate_policy(nb.policy)!
	if nb.cells.len > nb.policy.max_cells {
		return error('sandbox: notebook has ${nb.cells.len} cells > max_cells (${nb.policy.max_cells})')
	}
	order := nb.topological_order()!
	sw := time.new_stopwatch()
	mut executed := []string{}
	mut skipped := []string{}
	mut outputs := map[string]CellOutput{}

	for cid in order {
		idx := nb.cell_index(cid)
		if idx < 0 {
			continue
		}
		if only_dirty && nb.cells[idx].status == .executed {
			outputs[cid] = nb.cells[idx].output
			skipped << cid
			continue
		}
		mut upstream := map[string]CellOutput{}
		for dep in nb.cells[idx].depends_on {
			if dep in outputs {
				upstream[dep] = outputs[dep]
			} else {
				dep_idx := nb.cell_index(dep)
				if dep_idx >= 0 {
					upstream[dep] = nb.cells[dep_idx].output
				}
			}
		}
		res := execute_cell(nb.cells[idx], upstream, nb.policy) or {
			nb.cells[idx].status = .failed
			return err
		}
		nb.cells[idx].output = res
		nb.cells[idx].status = .executed
		outputs[cid] = res
		executed << cid
	}

	return ExecutionSummary{
		executed_cells: executed
		skipped_cells:  skipped
		total_ms:       f64(sw.elapsed().microseconds()) / 1000.0
	}
}

fn run_markdown_kernel(cell Cell) CellOutput {
	return CellOutput{
		mime: 'text/markdown'
		text: cell.source
	}
}

fn run_vsl_stats_kernel(cell Cell, upstream map[string]CellOutput) !CellOutput {
	mut vals := []f64{}
	if up_id := cell.params['upstream_cell'] {
		up := upstream[up_id] or {
			return error('vsl.stats_summary: missing upstream cell `${up_id}`')
		}
		payload := json2.decode[SeriesPayloadDto](up.json_payload) or {
			return error('vsl.stats_summary: invalid upstream series JSON: ${err}')
		}
		vals = payload.ys.clone()
	} else {
		raw := cell.params['values'] or { '1.0,2.0,3.0,4.0,5.0' }
		vals = parse_csv_f64_list(raw, 4096)!
	}
	ddof := strconv.atoi(cell.params['ddof'] or { '1' }) or { 1 }
	sum := vslstats.summarize_with_policy(vals, ddof, .reject)!
	json_out := '{"count":${sum.count},"mean":${sum.mean:.6f},"variance":${sum.variance:.6f},"stddev":${sum.stddev:.6f},"min":${sum.min:.6f},"max":${sum.max:.6f}}'
	return CellOutput{
		mime:         'application/json'
		text:         'VSL Stats: n=${sum.count} mean=${sum.mean:.4f} stddev=${sum.stddev:.4f} min=${sum.min:.4f} max=${sum.max:.4f}'
		json_payload: json_out
		metrics:      {
			'count':  f64(sum.count)
			'max':    sum.max
			'mean':   sum.mean
			'min':    sum.min
			'stddev': sum.stddev
		}
	}
}

fn run_vsl_ode_kernel(cell Cell) !CellOutput {
	omega := strconv.atof64(cell.params['omega'] or { '2.0' }) or { 2.0 }
	damping := strconv.atof64(cell.params['damping'] or { '0.15' }) or { 0.15 }
	steps := int(math.clamp(f64(strconv.atoi(cell.params['steps'] or { '40' }) or { 40 }), 8.0, 200.0))
	t_end := math.clamp(strconv.atof64(cell.params['t_end'] or { '6.0' }) or { 6.0 }, 0.5, 20.0)

	mut times := []f64{len: steps}
	for i in 0 .. steps {
		times[i] = t_end * f64(i) / f64(steps - 1)
	}
	rhs := fn [omega, damping] (_ f64, y []f64, _ []f64) []f64 {
		return [y[1], -omega * omega * y[0] - damping * y[1]]
	}
	res := ode.solve_rk45(rhs, ode.RK45Params{
		t_start:       0.0
		t_end:         t_end
		initial_state: [1.0, 0.0]
		output_times:  times
		abs_tol:       1e-8
		rel_tol:       1e-7
	})!
	mut ys := []f64{cap: res.sampled_states.len}
	for st in res.sampled_states {
		ys << st[0]
	}
	payload := SeriesPayloadDto{
		xs: res.sampled_times
		ys: ys
	}
	svg := viz.render_line_plot_svg([
		viz.LineSeries{
			name:        'x(t)'
			xs:          res.sampled_times
			ys:          ys
			color_index: 0
		},
	], viz.PlotConfig{
		title:   if cell.title.len > 0 { cell.title } else { 'VSL RK45 Damped Harmonic Oscillator' }
		x_label: 't'
		y_label: 'x(t)'
	})!
	return CellOutput{
		mime:         'image/svg+xml'
		text:         'VSL RK45 solved ${ys.len} points (final x=${ys.last():.4f})'
		json_payload: json2.encode(payload, legacy_layout: true)
		svg:          svg
		metrics:      {
			'final_x': ys.last()
			'points':  f64(ys.len)
		}
	}
}

fn run_vtl_tensor_kernel(cell Cell) !CellOutput {
	raw_vals := cell.params['values'] or { '1.0,2.5,3.5,4.0,5.5,6.0' }
	vals := parse_csv_f64_list(raw_vals, 4096)!
	shape := if s_raw := cell.params['shape'] {
		parse_csv_int_list(s_raw, 8)!
	} else {
		[vals.len]
	}
	mut prod := 1
	for d in shape {
		if d <= 0 {
			return error('vtl.tensor_summary: shape dimensions must be positive')
		}
		prod *= d
	}
	if prod != vals.len {
		return error('vtl.tensor_summary: shape product ${prod} != values length ${vals.len}')
	}
	t := vtl.from_array[f64](vals, shape)!
	arr := t.to_array()
	sum := vslstats.summarize_with_policy(arr, 0, .reject)!

	// 5-bin histogram
	mut hist := [0, 0, 0, 0, 0]
	span := if sum.max - sum.min > 1e-12 { sum.max - sum.min } else { 1.0 }
	for v in arr {
		mut bin := int(((v - sum.min) / span) * 5.0)
		if bin >= 5 {
			bin = 4
		}
		if bin < 0 {
			bin = 0
		}
		hist[bin]++
	}
	svg := viz.render_tensor_summary_svg(viz.TensorSummarySpec{
		name:      if cell.title.len > 0 { cell.title } else { cell.id }
		shape:     t.shape
		dtype:     'f64'
		min:       sum.min
		max:       sum.max
		mean:      sum.mean
		stddev:    sum.stddev
		histogram: hist
	}, viz.VisualConfig{})!
	return CellOutput{
		mime:         'image/svg+xml'
		text:         'VTL Tensor shape=${t.shape} size=${t.size} mean=${sum.mean:.4f}'
		json_payload: '{"shape":"${t.shape}","size":${t.size},"mean":${sum.mean:.6f},"stddev":${sum.stddev:.6f},"min":${sum.min:.6f},"max":${sum.max:.6f}}'
		svg:          svg
		metrics:      {
			'max':    sum.max
			'mean':   sum.mean
			'min':    sum.min
			'size':   f64(t.size)
			'stddev': sum.stddev
		}
	}
}

fn run_vql_bloch_kernel(cell Cell) !CellOutput {
	theta := strconv.atof64(cell.params['theta'] or { '1.04719755' }) or { 1.04719755 }
	phi := strconv.atof64(cell.params['phi'] or { '0.52359878' }) or { 0.52359878 }
	mut circ := qcore.new_circuit(1, 0)!
	circ.ry(0, theta)!
	circ.rz(0, phi)!
	dm := qsim.simulate_density_matrix(circ, qsim.SimulationConfig{
		use_seed: true
		seed:     42
	})!
	rho00 := dm.get(0, 0)
	rho01 := dm.get(0, 1)
	rho10 := dm.get(1, 0)
	rho11 := dm.get(1, 1)
	bx := 2.0 * rho01.re
	by := 2.0 * rho10.im
	bz := rho00.re - rho11.re
	p0 := rho00.re
	p1 := rho11.re
	purity := rho00.re * rho00.re + rho11.re * rho11.re + 2.0 * (rho01.re * rho01.re + rho01.im * rho01.im)

	svg := viz.render_bloch_state_svg(viz.BlochStateSpec{
		label:  if cell.title.len > 0 { cell.title } else { 'Ry(${theta:.2f}) Rz(${phi:.2f}) |0>' }
		x:      bx
		y:      by
		z:      bz
		purity: purity
		prob_0: p0
		prob_1: p1
	}, viz.VisualConfig{})!
	return CellOutput{
		mime:         'image/svg+xml'
		text:         'VQL Bloch: (<X>=${bx:.4f}, <Y>=${by:.4f}, <Z>=${bz:.4f}), P(|0>)=${p0:.4f}'
		json_payload: '{"x":${bx:.6f},"y":${by:.6f},"z":${bz:.6f},"purity":${purity:.6f},"prob_0":${p0:.6f},"prob_1":${p1:.6f}}'
		svg:          svg
		metrics:      {
			'prob_0': p0
			'prob_1': p1
			'purity': purity
			'x':      bx
			'y':      by
			'z':      bz
		}
	}
}

fn run_vql_qec_kernel(cell Cell) !CellOutput {
	steane := qec.steane_7_1_3()!
	dec := qec.new_syndrome_decoder(steane, 1)!
	qubit := strconv.atoi(cell.params['qubit'] or { '3' }) or { 3 }
	if qubit < 0 || qubit >= steane.n {
		return error('vql.qec_steane: qubit ${qubit} out of range [0, ${steane.n})')
	}
	pauli_kind := match (cell.params['pauli'] or { 'y' }).to_lower() {
		'x' { qec.Pauli.x }
		'z' { qec.Pauli.z }
		else { qec.Pauli.y }
	}
	err_p := qec.pauli_single(steane.n, qubit, pauli_kind)!
	syn := qec.extract_syndrome(steane, err_p)!
	rec, ok := dec.decode_and_verify(err_p)!
	svg := viz.render_qec_syndrome_svg(viz.QecSyndromeSpec{
		code_name:      'Steane [[7,1,3]]'
		n_qubits:       steane.n
		syndrome:       syn
		error_pauli:    err_p.str()
		recovery_pauli: rec.str()
		verified:       ok
	}, viz.VisualConfig{})!
	return CellOutput{
		mime:         'image/svg+xml'
		text:         'VQL Steane QEC: error=${err_p} recovery=${rec} verified=${ok}'
		json_payload: '{"syndrome":"${qec.syndrome_key(syn)}","error":"${err_p}","recovery":"${rec}","verified":${ok}}'
		svg:          svg
		metrics:      {
			'n_qubits': f64(steane.n)
			'verified': if ok { 1.0 } else { 0.0 }
		}
	}
}

fn run_vdl_query_kernel(cell Cell) !CellOutput {
	csv_text := cell.params['csv'] or {
		'id,group,score\n1,alpha,10.0\n2,alpha,20.0\n3,beta,35.0\n4,beta,45.0\n'
	}
	group_col := cell.params['group_col'] or { 'group' }
	agg_col := cell.params['agg_col'] or { 'score' }
	df := vdlio.from_csv(csv_text)!
	if df.height() > 10_000 {
		return error('vdl.frame_query: inline CSV exceeds 10,000-row sandbox cap')
	}
	summary := lazy.scan(df)
		.filter(lazy.is_not_null(lazy.col(agg_col)))
		.group_by_agg([group_col], [
			frame.AggSpec{
				column: agg_col
				op:     .mean
				alias:  'mean_${agg_col}'
			},
			frame.AggSpec{
				column: agg_col
				op:     .count
				alias:  'count_${agg_col}'
			},
		])
		.collect()!
	jsonl := vdlio.to_jsonl(summary)!
	return CellOutput{
		mime:         'application/json'
		text:         summary.pretty(16)
		json_payload: jsonl
		metrics:      {
			'input_rows':  f64(df.height())
			'output_rows': f64(summary.height())
		}
	}
}

fn run_vsciml_pinn_kernel(cell Cell) !CellOutput {
	epochs := int(math.clamp(f64(strconv.atoi(cell.params['epochs'] or { '120' }) or { 120 }), 10.0, 400.0))
	n_colloc := int(math.clamp(f64(strconv.atoi(cell.params['n_collocation'] or { '17' }) or { 17 }), 5.0, 41.0))
	rhs := fn (x f64) f64 {
		return math.pi * math.pi * math.sin(math.pi * x)
	}
	model, res := pinn.solve_poisson_1d(rhs, 0.0, 1.0, 0.0, 0.0, pinn.PinnConfig{
		hidden_dims:   [12, 12]
		activation:    .tanh
		n_collocation: n_colloc
		bc_weight:     30.0
		learning_rate: 0.02
		epochs:        epochs
		optimizer:     .adam
		seed:          42
	})!
	mut xs := []f64{len: 25}
	mut exact := []f64{len: 25}
	for i in 0 .. 25 {
		x := f64(i) / 24.0
		xs[i] = x
		exact[i] = math.sin(math.pi * x)
	}
	pred := model.predict_1d(xs)!
	rel_l2 := pinn.relative_l2_error(pred, exact)!
	svg := viz.render_line_plot_svg([
		viz.LineSeries{
			name:        'Exact sin(pi*x)'
			xs:          xs
			ys:          exact
			color_index: 0
		},
		viz.LineSeries{
			name:        'VSciML PINN'
			xs:          xs
			ys:          pred
			color_index: 1
		},
	], viz.PlotConfig{
		title:   if cell.title.len > 0 { cell.title } else { 'VSciML 1D Poisson PINN' }
		x_label: 'x'
		y_label: 'u(x)'
	})!
	payload := SeriesPayloadDto{
		xs: xs
		ys: pred
	}
	return CellOutput{
		mime:         'image/svg+xml'
		text:         'VSciML PINN 1D Poisson: final_loss=${res.final_loss:.6f} relative_l2=${rel_l2:.6f}'
		json_payload: json2.encode(payload, legacy_layout: true)
		svg:          svg
		metrics:      {
			'final_loss':  res.final_loss
			'relative_l2': rel_l2
		}
	}
}

fn run_vsim_cartpole_kernel(cell Cell) !CellOutput {
	steps := int(math.clamp(f64(strconv.atoi(cell.params['steps'] or { '120' }) or { 120 }), 10.0, 500.0))
	dt := 0.02
	mut cp := physics.CartPole{
		x:         0.25
		x_dot:     0.0
		theta:     0.15
		theta_dot: -0.02
	}
	ad, bd := cp.linearize_upright_discrete(dt)!
	q := la.Matrix.deep2([
		[1.0, 0.0, 0.0, 0.0],
		[0.0, 0.1, 0.0, 0.0],
		[0.0, 0.0, 20.0, 0.0],
		[0.0, 0.0, 0.0, 2.0],
	])
	r := la.Matrix.deep2([[0.1]])
	lqr := control.solve_discrete_lqr(ad, bd, q, r, control.LQRConfig{
		u_min: [-20.0]
		u_max: [20.0]
	})!

	mut ts := []f64{cap: steps}
	mut thetas := []f64{cap: steps}
	target := [0.0, 0.0, 0.0, 0.0]
	for i in 0 .. steps {
		u := lqr.compute_action(cp.state(), target)!
		cp.step(u[0], dt, .rk4)!
		ts << f64(i + 1) * dt
		thetas << cp.theta
	}

	limits := safety.SafetyLimits{
		pos_min:    [-2.4, -0.20944]
		pos_max:    [2.4, 0.20944]
		vel_max:    [10.0, 10.0]
		torque_max: [20.0]
	}
	policy_fn := fn [lqr] (obs []f64) ![]f64 {
		return lqr.compute_action(obs, [0.0, 0.0, 0.0, 0.0])
	}
	cert := safety.verify_cartpole_envelope('studio-cartpole-lqr', policy_fn, limits, 3, 150, 42)!
	svg := viz.render_line_plot_svg([
		viz.LineSeries{
			name:        'theta (rad)'
			xs:          ts
			ys:          thetas
			color_index: 2
		},
	], viz.PlotConfig{
		title:   if cell.title.len > 0 { cell.title } else { 'VSim CartPole LQR (Simulation-Only)' }
		x_label: 'time (s)'
		y_label: 'theta (rad)'
	})!
	payload := SeriesPayloadDto{
		xs: ts
		ys: thetas
	}
	return CellOutput{
		mime:         'image/svg+xml'
		text:         'VSim CartPole LQR: final_theta=${cp.theta:.6f} rad, safety_passed=${cert.passed}'
		json_payload: json2.encode(payload, legacy_layout: true)
		svg:          svg
		metrics:      {
			'envelope_margin': cert.envelope_margin
			'final_theta':     cp.theta
			'safety_passed':   if cert.passed { 1.0 } else { 0.0 }
		}
	}
}

fn run_viz_line_plot_kernel(cell Cell, upstream map[string]CellOutput) !CellOutput {
	mut series := []viz.LineSeries{}
	if up_id := cell.params['upstream_cell'] {
		up := upstream[up_id] or {
			return error('viz.line_plot: missing upstream cell `${up_id}`')
		}
		payload := json2.decode[SeriesPayloadDto](up.json_payload) or {
			return error('viz.line_plot: upstream cell `${up_id}` JSON invalid: ${err}')
		}
		series << viz.LineSeries{
			name:        cell.params['series_name'] or { up_id }
			xs:          payload.xs
			ys:          payload.ys
			color_index: 0
		}
	} else {
		xs := parse_csv_f64_list(cell.params['xs'] or { '0,1,2,3' }, 4096)!
		ys := parse_csv_f64_list(cell.params['ys'] or { '0,1,4,9' }, 4096)!
		series << viz.LineSeries{
			name:        cell.params['series_name'] or { 'series' }
			xs:          xs
			ys:          ys
			color_index: 0
		}
	}
	svg := viz.render_line_plot_svg(series, viz.PlotConfig{
		title:   if cell.title.len > 0 { cell.title } else { 'Studio Line Plot' }
		x_label: cell.params['x_label'] or { 'x' }
		y_label: cell.params['y_label'] or { 'y' }
	})!
	return CellOutput{
		mime:         'image/svg+xml'
		text:         'Rendered accessible WCAG 2.2 AA line plot SVG'
		json_payload: viz.render_plot_json(series, viz.PlotConfig{ title: cell.title })!
		svg:          svg
	}
}

fn run_viz_pqc_kernel(cell Cell) !CellOutput {
	raw := cell.params['report_json'] or {
		return error('viz.pqc_risk: missing `report_json` parameter')
	}
	rep := viz.parse_pqc_migration_report_json(raw)!
	svg := viz.render_pqc_risk_svg(rep, viz.VisualConfig{
		title: if cell.title.len > 0 { cell.title } else { 'PQC Migration Risk Summary' }
	})!
	return CellOutput{
		mime:         'image/svg+xml'
		text:         'PQC Risk: total=${rep.summary.total} quantum_vulnerable=${rep.summary.quantum_vulnerable} migration_required=${rep.summary.migration_required}'
		json_payload: viz.render_pqc_risk_json(rep)
		svg:          svg
		metrics:      {
			'pqc_standardized':   f64(rep.summary.pqc_standardized)
			'quantum_vulnerable': f64(rep.summary.quantum_vulnerable)
			'total_findings':     f64(rep.summary.total)
		}
	}
}

fn run_viz_trace_kernel(cell Cell) !CellOutput {
	raw := cell.params['trace_json'] or {
		return error('viz.ai_trace: missing `trace_json` parameter')
	}
	tr := viz.parse_ai_trace_json(raw)!
	svg := viz.render_ai_trace_svg(tr, viz.VisualConfig{
		title: if cell.title.len > 0 { cell.title } else { 'AI Trace Timeline' }
	})!
	return CellOutput{
		mime:         'image/svg+xml'
		text:         'AI Trace ${tr.trace_id}: spans=${tr.spans.len} eval_score=${tr.eval_score:.2f} passed=${tr.passed}'
		json_payload: raw
		svg:          svg
		metrics:      {
			'eval_score': tr.eval_score
			'spans':      f64(tr.spans.len)
		}
	}
}
