module viz

import json2
import math
import strings

// TraceSpan represents a single timed execution step in an AI agent or evaluation trace.
pub struct TraceSpan {
pub:
	span_id     string
	parent_id   string
	name        string
	kind        string = 'tool'
	start_ms    f64
	duration_ms f64
	status      string = 'ok'
	tokens      int
}

// AiTrace represents a complete agent/eval trace timeline for Studio visualization.
pub struct AiTrace {
pub:
	trace_id   string
	agent_name string
	model      string
	eval_score f64
	passed     bool
	spans      []TraceSpan
}

// parse_ai_trace_json decodes an AI agent/eval trace JSON payload with bounds validation.
pub fn parse_ai_trace_json(raw string) !AiTrace {
	trimmed := raw.trim_space()
	if trimmed.len == 0 {
		return error('viz.parse_ai_trace_json: input JSON is empty')
	}
	if trimmed.len > 1_048_576 {
		return error('viz.parse_ai_trace_json: input JSON exceeds 1 MiB safety limit')
	}
	trace := json2.decode[AiTrace](trimmed) or {
		return error('viz.parse_ai_trace_json: invalid AI trace JSON: ${err}')
	}
	if trace.trace_id.trim_space().len == 0 || trace.spans.len == 0 {
		return error('viz.parse_ai_trace_json: trace_id and spans must be non-empty')
	}
	return trace
}

// render_ai_trace_svg renders an accessible WCAG 2.2 AA AI agent/eval waterfall timeline SVG.
pub fn render_ai_trace_svg(trace AiTrace, cfg VisualConfig) !string {
	if trace.spans.len == 0 {
		return error('viz.render_ai_trace_svg: trace must contain at least one span')
	}
	mut max_end := 1.0
	for sp in trace.spans {
		if sp.start_ms < 0.0 || sp.duration_ms < 0.0 || math.is_nan(sp.start_ms)
			|| math.is_nan(sp.duration_ms) {
			return error('viz.render_ai_trace_svg: span `${sp.name}` has invalid timing')
		}
		end := sp.start_ms + sp.duration_ms
		if end > max_end {
			max_end = end
		}
	}

	eff_cfg := VisualConfig{
		...cfg
		title:       if cfg.title == 'Vlang Science Studio Visualization' {
			'AI Agent / Eval Trace: ${trace.agent_name}'
		} else {
			cfg.title
		}
		description: 'Trace ${trace.trace_id} (${trace.spans.len} spans, ${max_end:.1f} ms total, eval_score=${trace.eval_score:.2f}, passed=${trace.passed})'
		title_id:    'trace-title'
		desc_id:     'trace-desc'
	}

	mut sb := strings.new_builder(2048)
	sb.write_string(svg_open(eff_cfg, '')!)

	sb.writeln('  <text class="vs-title" x="28" y="34">${escape_xml(eff_cfg.title)}</text>')
	sb.writeln('  <text class="vs-muted" x="28" y="54">trace_id=${escape_xml(trace.trace_id)} | model=${escape_xml(trace.model)} | score=${trace.eval_score:.2f}</text>')

	badge_txt := if trace.passed { 'EVAL PASS' } else { 'EVAL FAIL' }
	badge_fill := if trace.passed { 'var(--vs-ok)' } else { 'var(--vs-danger)' }
	sb.writeln('  <rect x="${cfg.width - 140}" y="20" width="112" height="28" rx="6" fill="${badge_fill}"/>')
	sb.writeln('  <text x="${cfg.width - 84}" y="38" fill="var(--vs-bg)" font-size="11" font-weight="700" text-anchor="middle">${badge_txt}</text>')

	panel_h := f64(cfg.height) - 96.0
	sb.writeln('  <rect class="vs-panel" x="28" y="72" width="${cfg.width - 56}" height="${panel_h:.1f}" rx="8"/>')

	track_x := 220.0
	track_w := f64(cfg.width) - track_x - 44.0
	max_rows := math.min(trace.spans.len, int((panel_h - 32.0) / 34.0))
	for i in 0 .. max_rows {
		sp := trace.spans[i]
		y := 96.0 + f64(i) * 34.0
		bx := track_x + (sp.start_ms / max_end) * track_w
		bw := math.max(6.0, (sp.duration_ms / max_end) * track_w)
		color := match sp.status {
			'error', 'blocked' { 'var(--vs-danger)' }
			'warn' { 'var(--vs-warn)' }
			else {
				match sp.kind {
					'llm' { 'var(--vs-s0)' }
					'retriever' { 'var(--vs-s2)' }
					'guard' { 'var(--vs-s4)' }
					else { 'var(--vs-s1)' }
				}
			}
		}
		sb.writeln('  <text class="vs-label" x="42" y="${y + 14.0:.1f}">${escape_xml(sp.name)} [${escape_xml(sp.kind)}]</text>')
		sb.writeln('  <rect x="${track_x:.1f}" y="${y:.1f}" width="${track_w:.1f}" height="20" rx="4" fill="var(--vs-grid)" opacity="0.35"/>')
		sb.writeln('  <rect x="${bx:.1f}" y="${y:.1f}" width="${bw:.1f}" height="20" rx="4" fill="${color}"/>')
		sb.writeln('  <text class="vs-muted" x="${math.min(bx + bw + 6.0, track_x + track_w - 60.0):.1f}" y="${y + 14.0:.1f}">${sp.duration_ms:.1f}ms (${escape_xml(sp.status)})</text>')
	}
	sb.writeln('</svg>')
	return sb.str()
}
