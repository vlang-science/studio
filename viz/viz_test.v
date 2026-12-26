module viz

fn test_wcag_contrast_ratios_light_and_dark() {
	light := light_palette()
	dark := dark_palette()

	// Text >= 4.5:1 on both bg and panel
	assert contrast_ratio(light.text, light.bg) or { panic(err) } >= 4.5
	assert contrast_ratio(light.muted, light.bg) or { panic(err) } >= 4.5
	assert contrast_ratio(light.text, light.panel) or { panic(err) } >= 4.5
	assert contrast_ratio(light.muted, light.panel) or { panic(err) } >= 4.5
	assert contrast_ratio(light.axis, light.bg) or { panic(err) } >= 3.0
	for c in light.series_colors {
		assert contrast_ratio(c, light.bg) or { panic(err) } >= 3.0
	}

	assert contrast_ratio(dark.text, dark.bg) or { panic(err) } >= 4.5
	assert contrast_ratio(dark.muted, dark.bg) or { panic(err) } >= 4.5
	assert contrast_ratio(dark.text, dark.panel) or { panic(err) } >= 4.5
	assert contrast_ratio(dark.muted, dark.panel) or { panic(err) } >= 4.5
	assert contrast_ratio(dark.axis, dark.bg) or { panic(err) } >= 3.0
	for c in dark.series_colors {
		assert contrast_ratio(c, dark.bg) or { panic(err) } >= 3.0
	}

	// Heatmap 4-band text/fill ramp pairs must all satisfy >= 4.5:1 WCAG 2.2 AA normal text
	assert contrast_ratio('#ffffff', '#0c4a6e') or { panic(err) } >= 4.5
	assert contrast_ratio('#ffffff', '#0369a1') or { panic(err) } >= 4.5
	assert contrast_ratio('#0f172a', '#7dd3fc') or { panic(err) } >= 4.5
	assert contrast_ratio('#0f172a', '#e0f2fe') or { panic(err) } >= 4.5
}

fn test_plot_svg_accessibility_and_escaping() {
	svg := render_line_plot_svg([
		LineSeries{
			name:        'x & <y>'
			xs:          [0.0, 1.0, 2.0]
			ys:          [1.0, 2.5, 2.0]
			color_index: 0
		},
	], PlotConfig{
		title: 'Harmonic <Oscillator>'
	}) or { panic(err) }

	assert svg.contains('role="img"')
	assert svg.contains('<title id="plot-title">Harmonic &lt;Oscillator&gt;</title>')
	assert svg.contains('<desc id="plot-desc">')
	assert svg.contains('prefers-color-scheme: dark')
	assert svg.contains('x &amp; &lt;y&gt;')
}

fn test_plot_rejects_empty_series() {
	if _ := render_line_plot_svg([], PlotConfig{}) {
		assert false, 'expected error on empty series'
	}
}

fn test_heatmap_bloch_qec_tensor_svgs() {
	hm := render_heatmap_svg(HeatmapConfig{
		x_labels: ['q0', 'q1']
		y_labels: ['t0', 't1']
		values:   [[0.0, 0.35], [0.60, 1.0]]
	}) or { panic(err) }
	assert hm.contains('role="img"')
	assert hm.contains('0.60')
	assert hm.contains('#0369a1')
	assert hm.contains('#0c4a6e')
	assert !hm.contains('#0284c7')

	ts := render_tensor_summary_svg(TensorSummarySpec{
		name:      'weights'
		shape:     [4, 8]
		dtype:     'f64'
		min:       -1.0
		max:       1.0
		mean:      0.02
		stddev:    0.55
		histogram: [3, 8, 12, 6, 3]
	}, VisualConfig{}) or { panic(err) }
	assert ts.contains('[4 x 8]')
	assert ts.contains('role="img"')

	bloch := render_bloch_state_svg(BlochStateSpec{
		label:  '|+>'
		x:      1.0
		y:      0.0
		z:      0.0
		purity: 1.0
		prob_0: 0.5
		prob_1: 0.5
	}, VisualConfig{}) or { panic(err) }
	assert bloch.contains('<title id="bloch-title">')
	assert bloch.contains('P(|0&gt;) = 0.500')

	qec := render_qec_syndrome_svg(QecSyndromeSpec{
		code_name:      'Steane [[7,1,3]]'
		n_qubits:       7
		syndrome:       [u8(1), 0, 1, 0, 1, 0]
		error_pauli:    'IIYIIII'
		recovery_pauli: 'IIYIIII'
		verified:       true
	}, VisualConfig{}) or { panic(err) }
	assert qec.contains('VERIFIED')
	assert qec.contains('IIYIIII')
}

fn test_pqc_migration_report_visualizer_readonly() {
	sample_json := '{
		"target": "legacy_svc",
		"standard": "NIST IR 8547 / NIST SP 800-227",
		"findings": [
			{
				"source": "service.v",
				"line": 12,
				"primitive": "ECDSA/ECDH",
				"classification": "quantum-vulnerable",
				"nist_reference": "NIST IR 8547",
				"recommendation": "Migrate to ML-DSA-65",
				"v_snippet": "import vpqc.mldsa"
			}
		],
		"summary": {
			"total": 1,
			"quantum_vulnerable": 1,
			"quantum_weakened": 0,
			"pqc_standardized": 0,
			"hybrid_recommended": 0,
			"migration_required": true,
			"files_scanned": 2,
			"truncated": false
		}
	}'
	rep := parse_pqc_migration_report_json(sample_json) or { panic(err) }
	assert rep.summary.migration_required
	svg := render_pqc_risk_svg(rep, VisualConfig{}) or { panic(err) }
	assert svg.contains('MIGRATION REQUIRED')
	assert svg.contains('ECDSA/ECDH')
	assert svg.contains('role="img"')
}

fn test_ai_trace_visualizer() {
	trace_json := '{
		"trace_id": "tr-001",
		"agent_name": "science-copilot",
		"model": "qwen-local",
		"eval_score": 0.94,
		"passed": true,
		"spans": [
			{"span_id": "s1", "parent_id": "", "name": "prompt_guard", "kind": "guard", "start_ms": 0.0, "duration_ms": 2.5, "status": "ok", "tokens": 0},
			{"span_id": "s2", "parent_id": "s1", "name": "vdl_query", "kind": "retriever", "start_ms": 2.5, "duration_ms": 14.0, "status": "ok", "tokens": 120},
			{"span_id": "s3", "parent_id": "s1", "name": "synthesize", "kind": "llm", "start_ms": 16.5, "duration_ms": 48.0, "status": "ok", "tokens": 350}
		]
	}'
	tr := parse_ai_trace_json(trace_json) or { panic(err) }
	svg := render_ai_trace_svg(tr, VisualConfig{}) or { panic(err) }
	assert svg.contains('EVAL PASS')
	assert svg.contains('prompt_guard [guard]')
	assert svg.contains('role="img"')
}

fn test_vlib_svg_badge_bar_chart_and_rasterization() {
	badge := build_vlib_svg_badge('VSim Safety', 'simulation_only', '#047857') or { panic(err) }
	assert badge.contains('<svg')
	assert badge.contains('role="img"')
	assert badge.contains('simulation_only')

	bars := render_bar_chart_svg([
		BarItem{
			label:       'f16'
			value:       14.2
			color_index: 0
		},
		BarItem{
			label:       'q8_0'
			value:       7.8
			color_index: 1
		},
		BarItem{
			label:       'q4_k_m'
			value:       4.6
			color_index: 2
		},
	], BarChartConfig{
		title:   'GGUF Memory Footprint'
		y_label: 'GiB'
		unit:    'GiB'
	}) or { panic(err) }
	assert bars.contains('role="img"')
	assert bars.contains('GGUF Memory Footprint')
	assert bars.contains('q4_k_m')

	raster := rasterize_svg_rgba(badge, 160, 22) or { panic(err) }
	assert raster.width == 160
	assert raster.height == 22
	assert raster.rgba.len == 160 * 22 * 4
}
