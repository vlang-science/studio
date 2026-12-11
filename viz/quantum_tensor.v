module viz

import math
import strings

// TensorSummarySpec holds shape, dtype, summary moments, and histogram counts for a `vtl` tensor.
pub struct TensorSummarySpec {
pub:
	name      string
	shape     []int
	dtype     string = 'f64'
	min       f64
	max       f64
	mean      f64
	stddev    f64
	histogram []int
}

// BlochStateSpec holds 1-qubit Bloch vector coordinates and computational basis probabilities.
pub struct BlochStateSpec {
pub:
	label  string = '|psi>'
	x      f64
	y      f64
	z      f64
	purity f64 = 1.0
	prob_0 f64 = 0.5
	prob_1 f64 = 0.5
}

// QecSyndromeSpec holds stabilizer syndrome measurements, injected Pauli error, recovery, and verification.
pub struct QecSyndromeSpec {
pub:
	code_name      string = 'Steane [[7,1,3]]'
	n_qubits       int
	syndrome       []u8
	error_pauli    string
	recovery_pauli string
	verified       bool
}

// render_tensor_summary_svg renders a `vtl` tensor shape badge, statistics card, and histogram SVG.
pub fn render_tensor_summary_svg(spec TensorSummarySpec, cfg VisualConfig) !string {
	if spec.shape.len == 0 {
		return error('viz.render_tensor_summary_svg: tensor shape must not be empty')
	}
	for d in spec.shape {
		if d <= 0 {
			return error('viz.render_tensor_summary_svg: invalid shape dimension ${d}')
		}
	}
	if math.is_nan(spec.mean) || math.is_nan(spec.stddev) || math.is_nan(spec.min)
		|| math.is_nan(spec.max) {
		return error('viz.render_tensor_summary_svg: summary metrics must be finite')
	}

	eff_cfg := VisualConfig{
		...cfg
		title:       if cfg.title == 'Vlang Science Studio Visualization' {
			'Tensor Summary: ${spec.name}'
		} else {
			cfg.title
		}
		description: 'VTL tensor shape ${spec.shape} (${spec.dtype}), mean ${spec.mean:.4f}, stddev ${spec.stddev:.4f}'
		title_id:    'tensor-title'
		desc_id:     'tensor-desc'
	}

	mut sb := strings.new_builder(2048)
	sb.write_string(svg_open(eff_cfg, '')!)

	let_name := if spec.name.len > 0 { spec.name } else { 'tensor' }
	mut shape_parts := []string{cap: spec.shape.len}
	mut total_elems := 1
	for d in spec.shape {
		shape_parts << '${d}'
		total_elems *= d
	}
	shape_str := '[' + shape_parts.join(' x ') + ']'

	sb.writeln('  <text class="vs-title" x="28" y="34">${escape_xml(eff_cfg.title)}</text>')
	sb.writeln('  <text class="vs-muted" x="28" y="54">name=${escape_xml(let_name)}  dtype=${escape_xml(spec.dtype)}  shape=${escape_xml(shape_str)}  elements=${total_elems}</text>')

	// Stats summary card
	sb.writeln('  <rect class="vs-panel" x="28" y="72" width="${cfg.width - 56}" height="74" rx="8"/>')
	col_step := f64(cfg.width - 80) / 4.0
	labels := ['Min', 'Mean', 'Stddev', 'Max']
	vals := [spec.min, spec.mean, spec.stddev, spec.max]
	for i in 0 .. 4 {
		cx := 44.0 + f64(i) * col_step
		sb.writeln('  <text class="vs-muted" x="${cx:.1f}" y="98">${labels[i]}</text>')
		sb.writeln('  <text class="vs-title" x="${cx:.1f}" y="124">${vals[i]:.4f}</text>')
	}

	// Histogram panel
	hist_y := 168.0
	hist_h := f64(cfg.height) - hist_y - 42.0
	hist_w := f64(cfg.width - 56)
	sb.writeln('  <rect class="vs-panel" x="28" y="${hist_y:.1f}" width="${hist_w:.1f}" height="${hist_h:.1f}" rx="8"/>')
	bins := if spec.histogram.len > 0 { spec.histogram } else { [1] }
	mut max_bin := 1
	for b in bins {
		if b > max_bin {
			max_bin = b
		}
	}
	bar_gap := 8.0
	bar_w := (hist_w - 32.0 - bar_gap * f64(bins.len - 1)) / f64(bins.len)
	for i, b in bins {
		bh := (f64(b) / f64(max_bin)) * (hist_h - 48.0)
		bx := 44.0 + f64(i) * (bar_w + bar_gap)
		by := hist_y + hist_h - 24.0 - bh
		sb.writeln('  <rect x="${bx:.1f}" y="${by:.1f}" width="${if bar_w > 4.0 {
			bar_w
		} else {
			4.0
		}:.1f}" height="${bh:.1f}" rx="3" fill="var(--vs-s0)"/>')
		sb.writeln('  <text class="vs-muted" x="${bx + bar_w * 0.5:.1f}" y="${hist_y + hist_h - 8.0:.1f}" text-anchor="middle">${b}</text>')
	}
	sb.writeln('</svg>')
	return sb.str()
}

// render_bloch_state_svg renders a single-qubit Bloch sphere projection and basis probability bars.
pub fn render_bloch_state_svg(state BlochStateSpec, cfg VisualConfig) !string {
	for val in [state.x, state.y, state.z, state.purity, state.prob_0, state.prob_1] {
		if math.is_nan(val) || math.is_inf(val, 0) {
			return error('viz.render_bloch_state_svg: Bloch coordinates and probabilities must be finite')
		}
	}
	eff_cfg := VisualConfig{
		...cfg
		title:       if cfg.title == 'Vlang Science Studio Visualization' {
			'Bloch State Projection: ${state.label}'
		} else {
			cfg.title
		}
		description: 'Bloch vector (${state.x:.3f}, ${state.y:.3f}, ${state.z:.3f}), P(|0>)=${state.prob_0:.3f}, P(|1>)=${state.prob_1:.3f}'
		title_id:    'bloch-title'
		desc_id:     'bloch-desc'
	}

	mut sb := strings.new_builder(2048)
	sb.write_string(svg_open(eff_cfg, '')!)

	sb.writeln('  <text class="vs-title" x="28" y="34">${escape_xml(eff_cfg.title)}</text>')

	cx := 210.0
	cy := 228.0
	rad := 120.0
	sb.writeln('  <circle class="vs-panel" cx="${cx:.1f}" cy="${cy:.1f}" r="${rad:.1f}"/>')
	sb.writeln('  <ellipse fill="none" stroke="var(--vs-grid)" stroke-width="1.5" stroke-dasharray="4 4" cx="${cx:.1f}" cy="${cy:.1f}" rx="${rad:.1f}" ry="34"/>')
	sb.writeln('  <line class="vs-axis" x1="${cx - rad:.1f}" y1="${cy:.1f}" x2="${cx + rad:.1f}" y2="${cy:.1f}"/>')
	sb.writeln('  <line class="vs-axis" x1="${cx:.1f}" y1="${cy - rad:.1f}" x2="${cx:.1f}" y2="${cy + rad:.1f}"/>')

	// Basis pole labels
	sb.writeln('  <text class="vs-label" x="${cx:.1f}" y="${cy - rad - 10.0:.1f}" text-anchor="middle">|0&gt; (+Z)</text>')
	sb.writeln('  <text class="vs-label" x="${cx:.1f}" y="${cy + rad + 20.0:.1f}" text-anchor="middle">|1&gt; (-Z)</text>')
	sb.writeln('  <text class="vs-label" x="${cx + rad + 10.0:.1f}" y="${cy + 4.0:.1f}">|+&gt; (+X)</text>')
	sb.writeln('  <text class="vs-label" x="${cx - rad - 10.0:.1f}" y="${cy + 4.0:.1f}" text-anchor="end">|-&gt; (-X)</text>')

	// Orthographic projection: px = cx + (x + 0.35*y)*rad*0.85, py = cy - (z - 0.25*y)*rad*0.85
	vx := cx + math.clamp(state.x + 0.35 * state.y, -1.0, 1.0) * rad * 0.90
	vy := cy - math.clamp(state.z - 0.25 * state.y, -1.0, 1.0) * rad * 0.90
	sb.writeln('  <line x1="${cx:.1f}" y1="${cy:.1f}" x2="${vx:.1f}" y2="${vy:.1f}" stroke="var(--vs-s2)" stroke-width="3.5" stroke-linecap="round"/>')
	sb.writeln('  <circle cx="${vx:.1f}" cy="${vy:.1f}" r="6" fill="var(--vs-s2)" stroke="var(--vs-bg)" stroke-width="1.5"/>')

	// Right-side telemetry panel
	px := 390.0
	pw := f64(cfg.width) - px - 28.0
	sb.writeln('  <rect class="vs-panel" x="${px:.1f}" y="78" width="${pw:.1f}" height="280" rx="8"/>')
	sb.writeln('  <text class="vs-title" x="${px + 18.0:.1f}" y="110">State Telemetry</text>')
	sb.writeln('  <text class="vs-label" x="${px + 18.0:.1f}" y="138">&lt;X&gt; = ${state.x:.4f}</text>')
	sb.writeln('  <text class="vs-label" x="${px + 18.0:.1f}" y="160">&lt;Y&gt; = ${state.y:.4f}</text>')
	sb.writeln('  <text class="vs-label" x="${px + 18.0:.1f}" y="182">&lt;Z&gt; = ${state.z:.4f}</text>')
	sb.writeln('  <text class="vs-label" x="${px + 18.0:.1f}" y="204">Purity = ${state.purity:.4f}</text>')

	bar_w := pw - 36.0
	p0_w := math.clamp(state.prob_0, 0.0, 1.0) * bar_w
	p1_w := math.clamp(state.prob_1, 0.0, 1.0) * bar_w
	sb.writeln('  <text class="vs-label" x="${px + 18.0:.1f}" y="240">P(|0&gt;) = ${state.prob_0:.3f}</text>')
	sb.writeln('  <rect x="${px + 18.0:.1f}" y="248" width="${bar_w:.1f}" height="16" rx="4" fill="var(--vs-grid)"/>')
	sb.writeln('  <rect x="${px + 18.0:.1f}" y="248" width="${p0_w:.1f}" height="16" rx="4" fill="var(--vs-s0)"/>')
	sb.writeln('  <text class="vs-label" x="${px + 18.0:.1f}" y="290">P(|1&gt;) = ${state.prob_1:.3f}</text>')
	sb.writeln('  <rect x="${px + 18.0:.1f}" y="298" width="${bar_w:.1f}" height="16" rx="4" fill="var(--vs-grid)"/>')
	sb.writeln('  <rect x="${px + 18.0:.1f}" y="298" width="${p1_w:.1f}" height="16" rx="4" fill="var(--vs-s1)"/>')

	sb.writeln('</svg>')
	return sb.str()
}

// render_qec_syndrome_svg renders a quantum error correction syndrome bit array and recovery status SVG.
pub fn render_qec_syndrome_svg(spec QecSyndromeSpec, cfg VisualConfig) !string {
	if spec.n_qubits <= 0 || spec.syndrome.len == 0 {
		return error('viz.render_qec_syndrome_svg: n_qubits and syndrome must be non-empty')
	}
	eff_cfg := VisualConfig{
		...cfg
		title:       if cfg.title == 'Vlang Science Studio Visualization' {
			'QEC Syndrome & Recovery: ${spec.code_name}'
		} else {
			cfg.title
		}
		description: 'Syndrome length ${spec.syndrome.len} across ${spec.n_qubits} physical qubits, verified=${spec.verified}'
		title_id:    'qec-title'
		desc_id:     'qec-desc'
	}

	mut sb := strings.new_builder(2048)
	sb.write_string(svg_open(eff_cfg, '')!)
	sb.writeln('  <text class="vs-title" x="28" y="34">${escape_xml(eff_cfg.title)}</text>')
	status_text := if spec.verified {
		'VERIFIED (Stabilizer Equivalent)'
	} else {
		'UNVERIFIED / LOGICAL ERROR'
	}
	status_color := if spec.verified { 'var(--vs-ok)' } else { 'var(--vs-danger)' }
	sb.writeln('  <rect x="28" y="50" width="260" height="26" rx="5" fill="${status_color}"/>')
	sb.writeln('  <text x="158" y="67" fill="var(--vs-bg)" font-size="12" font-weight="700" text-anchor="middle">${status_text}</text>')

	// Stabilizer syndrome cells (explicit 0/1 text + distinct stroke/fill so never color-only)
	sb.writeln('  <text class="vs-label" x="28" y="106">Stabilizer Syndrome Bits (${spec.syndrome.len}):</text>')
	cell_w := math.min(64.0, f64(cfg.width - 56) / f64(spec.syndrome.len) - 6.0)
	for i, bit in spec.syndrome {
		bx := 28.0 + f64(i) * (cell_w + 6.0)
		triggered := bit != 0
		fill := if triggered { 'var(--vs-warn)' } else { 'var(--vs-panel)' }
		txt_fill := if triggered { 'var(--vs-bg)' } else { 'var(--vs-text)' }
		sb.writeln('  <rect x="${bx:.1f}" y="118" width="${cell_w:.1f}" height="46" rx="6" fill="${fill}" stroke="var(--vs-border)" stroke-width="1.5"/>')
		sb.writeln('  <text x="${bx + cell_w * 0.5:.1f}" y="136" fill="${txt_fill}" font-size="10" text-anchor="middle">S${i}</text>')
		sb.writeln('  <text x="${bx + cell_w * 0.5:.1f}" y="155" fill="${txt_fill}" font-size="15" font-weight="700" text-anchor="middle">${if triggered {
			1
		} else {
			0
		}}</text>')
	}

	// Error & Recovery Summary Card
	sb.writeln('  <rect class="vs-panel" x="28" y="190" width="${cfg.width - 56}" height="150" rx="8"/>')
	sb.writeln('  <text class="vs-label" x="46" y="222">Physical Qubits: ${spec.n_qubits}</text>')
	sb.writeln('  <text class="vs-label" x="46" y="254">Injected Error Pauli: ${escape_xml(spec.error_pauli)}</text>')
	sb.writeln('  <text class="vs-label" x="46" y="286">Decoded Recovery Pauli: ${escape_xml(spec.recovery_pauli)}</text>')
	sb.writeln('  <text class="vs-muted" x="46" y="318">Computed via pure-V vql.qec.SyndromeDecoder (deterministic lookup)</text>')
	sb.writeln('</svg>')
	return sb.str()
}
