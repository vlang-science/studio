module viz

import json2
import math
import strings

// PqcFinding mirrors the read-only finding schema emitted by `vpqc.migration.InventoryReport`.
pub struct PqcFinding {
pub:
	source         string
	line           int
	primitive      string
	classification string
	nist_reference string
	recommendation string
	v_snippet      string
}

// PqcSummary mirrors the summary counts emitted by `vpqc.migration.InventoryReport`.
pub struct PqcSummary {
pub:
	total              int
	quantum_vulnerable int
	quantum_weakened   int
	pqc_standardized   int
	hybrid_recommended int
	migration_required bool
	files_scanned      int
	truncated          bool
}

// PqcMigrationReport represents a read-only PQC migration inventory JSON report (no secret material).
pub struct PqcMigrationReport {
pub:
	target   string
	standard string = 'NIST IR 8547 / NIST SP 800-227'
	findings []PqcFinding
	summary  PqcSummary
}

// parse_pqc_migration_report_json parses a bounded read-only `vpqc.migration` JSON report without importing `vpqc`.
pub fn parse_pqc_migration_report_json(raw string) !PqcMigrationReport {
	trimmed := raw.trim_space()
	if trimmed.len == 0 {
		return error('viz.parse_pqc_migration_report_json: input JSON is empty')
	}
	if trimmed.len > 1_048_576 {
		return error('viz.parse_pqc_migration_report_json: input JSON exceeds 1 MiB safety limit')
	}
	report := json2.decode[PqcMigrationReport](trimmed) or {
		return error('viz.parse_pqc_migration_report_json: invalid report schema: ${err}')
	}
	if report.target.trim_space().len == 0 {
		return error('viz.parse_pqc_migration_report_json: target must not be empty')
	}
	return report
}

// render_pqc_risk_svg renders a WCAG 2.2 AA read-only PQC migration risk breakdown SVG.
pub fn render_pqc_risk_svg(report PqcMigrationReport, cfg VisualConfig) !string {
	if report.target.trim_space().len == 0 {
		return error('viz.render_pqc_risk_svg: report target must not be empty')
	}
	eff_cfg := VisualConfig{
		...cfg
		title:       if cfg.title == 'Vlang Science Studio Visualization' {
			'PQC Migration Risk Summary: ${report.target}'
		} else {
			cfg.title
		}
		description: '${report.standard}; total=${report.summary.total}, quantum_vulnerable=${report.summary.quantum_vulnerable}, migration_required=${report.summary.migration_required}'
		title_id:    'pqc-title'
		desc_id:     'pqc-desc'
	}

	mut sb := strings.new_builder(2048)
	sb.write_string(svg_open(eff_cfg, '')!)

	sb.writeln('  <text class="vs-title" x="28" y="34">${escape_xml(eff_cfg.title)}</text>')
	sb.writeln('  <text class="vs-muted" x="28" y="54">Standard: ${escape_xml(report.standard)} | Files scanned: ${report.summary.files_scanned} | Read-only report (zero keys)</text>')

	badge_text := if report.summary.migration_required { 'MIGRATION REQUIRED' } else { 'PQC READY' }
	badge_fill := if report.summary.migration_required {
		'var(--vs-danger)'
	} else {
		'var(--vs-ok)'
	}
	sb.writeln('  <rect x="${cfg.width - 196}" y="20" width="168" height="28" rx="6" fill="${badge_fill}"/>')
	sb.writeln('  <text x="${cfg.width - 112}" y="38" fill="var(--vs-bg)" font-size="11" font-weight="700" text-anchor="middle">${badge_text}</text>')

	categories := [
		'Quantum-Vulnerable',
		'Quantum-Weakened',
		'Hybrid-Recommended',
		'PQC-Standardized',
	]
	counts := [
		report.summary.quantum_vulnerable,
		report.summary.quantum_weakened,
		report.summary.hybrid_recommended,
		report.summary.pqc_standardized,
	]
	colors := ['var(--vs-danger)', 'var(--vs-warn)', 'var(--vs-s0)', 'var(--vs-ok)']
	max_c := math.max(1, math.max(math.max(counts[0], counts[1]), math.max(counts[2], counts[3])))

	sb.writeln('  <rect class="vs-panel" x="28" y="74" width="${cfg.width - 56}" height="162" rx="8"/>')
	bar_max_w := f64(cfg.width) - 290.0
	for i in 0 .. 4 {
		y := 102.0 + f64(i) * 34.0
		bw := (f64(counts[i]) / f64(max_c)) * bar_max_w
		sb.writeln('  <text class="vs-label" x="44" y="${y + 13.0:.1f}">${categories[i]}</text>')
		sb.writeln('  <rect x="200" y="${y:.1f}" width="${bar_max_w:.1f}" height="18" rx="4" fill="var(--vs-grid)"/>')
		if bw > 0.0 {
			sb.writeln('  <rect x="200" y="${y:.1f}" width="${bw:.1f}" height="18" rx="4" fill="${colors[i]}"/>')
		}
		sb.writeln('  <text class="vs-label" x="${200.0 + bar_max_w + 12.0:.1f}" y="${y + 13.0:.1f}">${counts[i]}</text>')
	}

	// Findings preview table (top 4)
	sb.writeln('  <rect class="vs-panel" x="28" y="252" width="${cfg.width - 56}" height="${cfg.height - 274}" rx="8"/>')
	sb.writeln('  <text class="vs-label" x="44" y="276" font-weight="700">Top Findings (${report.findings.len} total)</text>')
	limit := math.min(4, report.findings.len)
	for i in 0 .. limit {
		f := report.findings[i]
		fy := 302.0 + f64(i) * 24.0
		line_txt := '${f.source}:${f.line} [${f.classification}] ${f.primitive} (${f.nist_reference})'
		sb.writeln('  <text class="vs-muted" x="44" y="${fy:.1f}">${escape_xml(line_txt)}</text>')
	}
	if report.findings.len == 0 {
		sb.writeln('  <text class="vs-muted" x="44" y="302">No cryptographic findings reported.</text>')
	}
	sb.writeln('</svg>')
	return sb.str()
}

// render_pqc_risk_json exports the parsed PQC migration summary as formatted JSON.
pub fn render_pqc_risk_json(report PqcMigrationReport) string {
	return json2.encode(report, prettify: true, legacy_layout: true)
}
