module viz

import json2
import math
import strings

// LineSeries represents a named 2D numeric series for line or scatter plots.
pub struct LineSeries {
pub:
	name        string
	xs          []f64
	ys          []f64
	color_index int
}

// PlotConfig configures scientific line and scatter SVG plots.
@[params]
pub struct PlotConfig {
pub:
	title        string    = 'Scientific Plot'
	description  string    = '2D numeric plot rendered with WCAG 2.2 AA contrast'
	x_label      string    = 'x'
	y_label      string    = 'y'
	width        int       = 760
	height       int       = 420
	theme        ThemeMode = .auto
	show_markers bool      = true
	show_grid    bool      = true
}

// HeatmapConfig configures a 2D numeric matrix heatmap SVG.
@[params]
pub struct HeatmapConfig {
pub:
	title       string = 'Scientific Heatmap'
	description string = '2D scalar matrix heatmap rendered with WCAG 2.2 AA labels'
	x_labels    []string
	y_labels    []string
	values      [][]f64
	width       int       = 720
	height      int       = 420
	theme       ThemeMode = .auto
}

fn validate_series_list(series_list []LineSeries) !(f64, f64, f64, f64) {
	if series_list.len == 0 {
		return error('viz.plot: at least one LineSeries is required')
	}
	mut x_min := math.inf(1)
	mut x_max := math.inf(-1)
	mut y_min := math.inf(1)
	mut y_max := math.inf(-1)
	mut total_points := 0
	for s in series_list {
		if s.xs.len != s.ys.len || s.xs.len == 0 {
			return error('viz.plot: series `${s.name}` must have equal non-zero xs and ys lengths')
		}
		for i in 0 .. s.xs.len {
			x := s.xs[i]
			y := s.ys[i]
			if math.is_nan(x) || math.is_inf(x, 0) || math.is_nan(y) || math.is_inf(y, 0) {
				return error('viz.plot: series `${s.name}` contains non-finite values')
			}
			if x < x_min {
				x_min = x
			}
			if x > x_max {
				x_max = x
			}
			if y < y_min {
				y_min = y
			}
			if y > y_max {
				y_max = y
			}
			total_points++
		}
	}
	if total_points == 0 {
		return error('viz.plot: no data points supplied')
	}
	if math.abs(x_max - x_min) < 1e-12 {
		x_min -= 0.5
		x_max += 0.5
	}
	if math.abs(y_max - y_min) < 1e-12 {
		y_min -= 0.5
		y_max += 0.5
	}
	return x_min, x_max, y_min, y_max
}

fn render_xy_plot_svg(series_list []LineSeries, cfg PlotConfig, connect_lines bool) !string {
	x_min, x_max, y_min, y_max := validate_series_list(series_list)!
	mut sb := strings.new_builder(2048)
	sb.write_string(svg_open(VisualConfig{
		title:       cfg.title
		description: cfg.description
		width:       cfg.width
		height:      cfg.height
		theme:       cfg.theme
		title_id:    'plot-title'
		desc_id:     'plot-desc'
	}, '')!)

	pad_l := 72.0
	pad_r := 28.0
	pad_t := 56.0
	pad_b := 62.0
	plot_w := f64(cfg.width) - pad_l - pad_r
	plot_h := f64(cfg.height) - pad_t - pad_b

	sb.writeln('  <text class="vs-title" x="${pad_l:.1f}" y="30">${escape_xml(cfg.title)}</text>')
	sb.writeln('  <rect class="vs-panel" x="${pad_l:.1f}" y="${pad_t:.1f}" width="${plot_w:.1f}" height="${plot_h:.1f}" rx="4"/>')

	// Gridlines & tick labels (5 ticks)
	n_ticks := 4
	for i in 0 .. n_ticks + 1 {
		frac := f64(i) / f64(n_ticks)
		gy := pad_t + plot_h * (1.0 - frac)
		gx := pad_l + plot_w * frac
		yv := y_min + (y_max - y_min) * frac
		xv := x_min + (x_max - x_min) * frac
		if cfg.show_grid {
			sb.writeln('  <line class="vs-grid" x1="${pad_l:.1f}" y1="${gy:.1f}" x2="${pad_l + plot_w:.1f}" y2="${gy:.1f}"/>')
			sb.writeln('  <line class="vs-grid" x1="${gx:.1f}" y1="${pad_t:.1f}" x2="${gx:.1f}" y2="${pad_t + plot_h:.1f}"/>')
		}
		sb.writeln('  <text class="vs-muted" x="${pad_l - 8.0:.1f}" y="${gy + 4.0:.1f}" text-anchor="end">${yv:.2f}</text>')
		sb.writeln('  <text class="vs-muted" x="${gx:.1f}" y="${pad_t + plot_h + 18.0:.1f}" text-anchor="middle">${xv:.2f}</text>')
	}

	sb.writeln('  <line class="vs-axis" x1="${pad_l:.1f}" y1="${pad_t:.1f}" x2="${pad_l:.1f}" y2="${pad_t + plot_h:.1f}"/>')
	sb.writeln('  <line class="vs-axis" x1="${pad_l:.1f}" y1="${pad_t + plot_h:.1f}" x2="${pad_l + plot_w:.1f}" y2="${pad_t + plot_h:.1f}"/>')
	sb.writeln('  <text class="vs-label" x="${pad_l + plot_w * 0.5:.1f}" y="${f64(cfg.height) - 14.0:.1f}" text-anchor="middle">${escape_xml(cfg.x_label)}</text>')
	sb.writeln('  <text class="vs-label" x="20" y="${pad_t + plot_h * 0.5:.1f}" text-anchor="middle" transform="rotate(-90 20 ${pad_t + plot_h * 0.5:.1f})">${escape_xml(cfg.y_label)}</text>')

	// Render each series using WCAG AA CSS variables --vs-s0..4
	for s_idx, s in series_list {
		c_idx := (if s.color_index >= 0 { s.color_index } else { s_idx }) % 5
		var_color := 'var(--vs-s${c_idx})'
		if connect_lines && s.xs.len >= 2 {
			mut pts := strings.new_builder(s.xs.len * 16)
			for i in 0 .. s.xs.len {
				px := pad_l + (s.xs[i] - x_min) / (x_max - x_min) * plot_w
				py := pad_t + (1.0 - (s.ys[i] - y_min) / (y_max - y_min)) * plot_h
				if i > 0 {
					pts.write_u8(` `)
				}
				pts.write_string('${px:.2f},${py:.2f}')
			}
			sb.writeln('  <polyline fill="none" stroke="${var_color}" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" points="${pts.str()}"/>')
		}
		if cfg.show_markers || !connect_lines {
			for i in 0 .. s.xs.len {
				px := pad_l + (s.xs[i] - x_min) / (x_max - x_min) * plot_w
				py := pad_t + (1.0 - (s.ys[i] - y_min) / (y_max - y_min)) * plot_h
				r := if connect_lines { 3.2 } else { 4.2 }
				sb.writeln('  <circle cx="${px:.2f}" cy="${py:.2f}" r="${r:.1f}" fill="${var_color}" stroke="var(--vs-bg)" stroke-width="1"/>')
			}
		}
		// Legend entry
		lx := pad_l + 12.0 + f64(s_idx) * 130.0
		if lx + 100.0 <= f64(cfg.width) - pad_r {
			sb.writeln('  <rect x="${lx:.1f}" y="${pad_t + 10.0:.1f}" width="12" height="12" rx="2" fill="${var_color}"/>')
			sb.writeln('  <text class="vs-label" x="${lx + 18.0:.1f}" y="${pad_t + 20.0:.1f}">${escape_xml(s.name)}</text>')
		}
	}

	sb.writeln('</svg>')
	return sb.str()
}

// render_line_plot_svg renders an accessible WCAG 2.2 AA multi-series SVG line plot.
pub fn render_line_plot_svg(series_list []LineSeries, cfg PlotConfig) !string {
	return render_xy_plot_svg(series_list, cfg, true)
}

// render_scatter_plot_svg renders an accessible WCAG 2.2 AA multi-series SVG scatter plot.
pub fn render_scatter_plot_svg(series_list []LineSeries, cfg PlotConfig) !string {
	return render_xy_plot_svg(series_list, cfg, false)
}

// render_heatmap_svg renders a 2D numeric matrix heatmap SVG with explicit numeric cell labels.
pub fn render_heatmap_svg(cfg HeatmapConfig) !string {
	if cfg.values.len == 0 || cfg.values[0].len == 0 {
		return error('viz.render_heatmap_svg: values matrix must be non-empty')
	}
	rows := cfg.values.len
	cols := cfg.values[0].len
	mut v_min := math.inf(1)
	mut v_max := math.inf(-1)
	for r in 0 .. rows {
		if cfg.values[r].len != cols {
			return error('viz.render_heatmap_svg: ragged matrix row ${r}')
		}
		for c in 0 .. cols {
			val := cfg.values[r][c]
			if math.is_nan(val) || math.is_inf(val, 0) {
				return error('viz.render_heatmap_svg: matrix contains non-finite value')
			}
			if val < v_min {
				v_min = val
			}
			if val > v_max {
				v_max = val
			}
		}
	}
	span := if math.abs(v_max - v_min) < 1e-12 { 1.0 } else { v_max - v_min }

	mut sb := strings.new_builder(2048)
	sb.write_string(svg_open(VisualConfig{
		title:       cfg.title
		description: cfg.description
		width:       cfg.width
		height:      cfg.height
		theme:       cfg.theme
		title_id:    'heatmap-title'
		desc_id:     'heatmap-desc'
	}, '')!)

	pad_l := 96.0
	pad_r := 32.0
	pad_t := 58.0
	pad_b := 48.0
	grid_w := f64(cfg.width) - pad_l - pad_r
	grid_h := f64(cfg.height) - pad_t - pad_b
	cell_w := grid_w / f64(cols)
	cell_h := grid_h / f64(rows)

	sb.writeln('  <text class="vs-title" x="${pad_l:.1f}" y="30">${escape_xml(cfg.title)}</text>')

	for r in 0 .. rows {
		if r < cfg.y_labels.len {
			cy := pad_t + (f64(r) + 0.5) * cell_h + 4.0
			sb.writeln('  <text class="vs-label" x="${pad_l - 8.0:.1f}" y="${cy:.1f}" text-anchor="end">${escape_xml(cfg.y_labels[r])}</text>')
		}
		for c in 0 .. cols {
			val := cfg.values[r][c]
			norm := (val - v_min) / span
			// Quantized high-contrast fill ramps (all 4 cell text/fill pairs >= 4.5:1 WCAG 2.2 AA)
			fill := if norm >= 0.75 {
				'#0c4a6e'
			} else if norm >= 0.50 {
				'#0369a1'
			} else if norm >= 0.25 {
				'#7dd3fc'
			} else {
				'#e0f2fe'
			}
			txt_fill := if norm >= 0.50 { '#ffffff' } else { '#0f172a' }
			x := pad_l + f64(c) * cell_w
			y := pad_t + f64(r) * cell_h
			sb.writeln('  <rect x="${x:.1f}" y="${y:.1f}" width="${cell_w - 2.0:.1f}" height="${cell_h - 2.0:.1f}" rx="4" fill="${fill}" stroke="var(--vs-border)" stroke-width="1"/>')
			if cell_w >= 34.0 && cell_h >= 22.0 {
				sb.writeln('  <text x="${x + cell_w * 0.5:.1f}" y="${y + cell_h * 0.5 + 4.0:.1f}" fill="${txt_fill}" font-size="11" font-weight="600" text-anchor="middle">${val:.2f}</text>')
			}
		}
	}
	for c in 0 .. cols {
		if c < cfg.x_labels.len {
			cx := pad_l + (f64(c) + 0.5) * cell_w
			sb.writeln('  <text class="vs-label" x="${cx:.1f}" y="${pad_t + grid_h + 20.0:.1f}" text-anchor="middle">${escape_xml(cfg.x_labels[c])}</text>')
		}
	}
	sb.writeln('</svg>')
	return sb.str()
}

struct PlotSeriesJsonDto {
	title   string
	x_label string
	y_label string
	series  []LineSeries
}

// render_plot_json encodes plot metadata and series arrays as deterministic formatted JSON.
pub fn render_plot_json(series_list []LineSeries, cfg PlotConfig) !string {
	validate_series_list(series_list)!
	dto := PlotSeriesJsonDto{
		title:   cfg.title
		x_label: cfg.x_label
		y_label: cfg.y_label
		series:  series_list
	}
	return json2.encode(dto, prettify: true, legacy_layout: true)
}
