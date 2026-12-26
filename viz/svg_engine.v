module viz

import math
import strings
import svg

// BarItem represents a single labeled bar value for WCAG 2.2 AA bar charts.
pub struct BarItem {
pub:
	label       string
	value       f64
	color_index int
}

// BarChartConfig configures an accessible WCAG 2.2 AA bar chart SVG.
@[params]
pub struct BarChartConfig {
pub:
	title       string = 'Scientific Bar Chart'
	description string = 'Bar comparison chart rendered with WCAG 2.2 AA contrast'
	y_label     string = 'value'
	unit        string
	width       int       = 760
	height      int       = 380
	theme       ThemeMode = .auto
}

// RasterizedChart holds an RGBA pixel buffer rasterized from an SVG via `vlib/svg`.
pub struct RasterizedChart {
pub:
	width  int
	height int
	rgba   []u8
}

// build_vlib_svg_badge builds a compact accessible badge SVG using V stdlib `vlib/svg`.
pub fn build_vlib_svg_badge(label string, value string, accent_hex string) !string {
	if label.trim_space().len == 0 || value.trim_space().len == 0 {
		return error('viz.build_vlib_svg_badge: label and value must be non-empty')
	}
	mut doc := svg.new(320, 44)
	doc.rect(1, 1, 318, 42, svg.fill('#0f172a'), svg.stroke('#334155'), svg.stroke_width(1.5))
	doc.rect(160, 1, 159, 42, svg.fill(accent_hex))
	doc.text(16, 27, label, svg.fill('#f8fafc'), svg.font_size(13))
	doc.text(176, 27, value, svg.fill('#ffffff'), svg.font_size(13))
	raw := doc.to_svg(svg.WriteOptions{
		minify: true
	})
	return raw.replace('<svg ', '<svg role="img" aria-label="${escape_xml(label)}: ${escape_xml(value)}" ')
}

// rasterize_svg_rgba parses an SVG document via `vlib/svg` and rasterizes it into an RGBA buffer.
pub fn rasterize_svg_rgba(svg_markup string, target_width int, target_height int) !RasterizedChart {
	if svg_markup.trim_space().len == 0 {
		return error('viz.rasterize_svg_rgba: empty SVG markup')
	}
	if target_width < 16 || target_width > 2048 || target_height < 16 || target_height > 2048 {
		return error('viz.rasterize_svg_rgba: target dimensions (${target_width}x${target_height}) out of bounds')
	}
	doc := svg.parse_svg(svg_markup)!
	img := doc.rasterize(svg.RasterOptions{
		width:  target_width
		height: target_height
	})!
	return RasterizedChart{
		width:  img.rect.dx()
		height: img.rect.dy()
		rgba:   img.pix
	}
}

// render_bar_chart_svg renders an accessible WCAG 2.2 AA vertical bar chart SVG.
pub fn render_bar_chart_svg(items []BarItem, cfg BarChartConfig) !string {
	if items.len == 0 {
		return error('viz.render_bar_chart_svg: at least one BarItem is required')
	}
	mut max_v := 0.0
	for item in items {
		if math.is_nan(item.value) || math.is_inf(item.value, 0) {
			return error('viz.render_bar_chart_svg: non-finite bar value for `${item.label}`')
		}
		if math.abs(item.value) > max_v {
			max_v = math.abs(item.value)
		}
	}
	if max_v < 1e-12 {
		max_v = 1.0
	}

	mut sb := strings.new_builder(2048)
	sb.write_string(svg_open(VisualConfig{
		title:       cfg.title
		description: cfg.description
		width:       cfg.width
		height:      cfg.height
		theme:       cfg.theme
		title_id:    'bar-title'
		desc_id:     'bar-desc'
	}, '')!)

	pad_l := 74.0
	pad_r := 28.0
	pad_t := 54.0
	pad_b := 66.0
	plot_w := f64(cfg.width) - pad_l - pad_r
	plot_h := f64(cfg.height) - pad_t - pad_b

	sb.writeln('  <text class="vs-title" x="${pad_l:.1f}" y="30">${escape_xml(cfg.title)}</text>')
	sb.writeln('  <rect class="vs-panel" x="${pad_l:.1f}" y="${pad_t:.1f}" width="${plot_w:.1f}" height="${plot_h:.1f}" rx="4"/>')

	for i in 0 .. 5 {
		frac := f64(i) / 4.0
		gy := pad_t + plot_h * (1.0 - frac)
		yv := max_v * frac
		sb.writeln('  <line class="vs-grid" x1="${pad_l:.1f}" y1="${gy:.1f}" x2="${pad_l + plot_w:.1f}" y2="${gy:.1f}"/>')
		sb.writeln('  <text class="vs-muted" x="${pad_l - 8.0:.1f}" y="${gy + 4.0:.1f}" text-anchor="end">${yv:.2f}</text>')
	}
	sb.writeln('  <line class="vs-axis" x1="${pad_l:.1f}" y1="${pad_t:.1f}" x2="${pad_l:.1f}" y2="${pad_t + plot_h:.1f}"/>')
	sb.writeln('  <line class="vs-axis" x1="${pad_l:.1f}" y1="${pad_t + plot_h:.1f}" x2="${pad_l + plot_w:.1f}" y2="${pad_t + plot_h:.1f}"/>')
	sb.writeln('  <text class="vs-label" x="20" y="${pad_t + plot_h * 0.5:.1f}" text-anchor="middle" transform="rotate(-90 20 ${pad_t + plot_h * 0.5:.1f})">${escape_xml(cfg.y_label)}</text>')

	slot_w := plot_w / f64(items.len)
	bar_w := math.clamp(slot_w * 0.62, 10.0, 72.0)
	for i, item in items {
		c_idx := (if item.color_index >= 0 { item.color_index } else { i }) % 5
		frac := math.clamp(math.abs(item.value) / max_v, 0.0, 1.0)
		bh := frac * (plot_h - 16.0)
		bx := pad_l + f64(i) * slot_w + (slot_w - bar_w) * 0.5
		by := pad_t + plot_h - bh
		val_text := if cfg.unit != '' {
			'${item.value:.2f} ${cfg.unit}'
		} else {
			'${item.value:.2f}'
		}
		sb.writeln('  <rect x="${bx:.1f}" y="${by:.1f}" width="${bar_w:.1f}" height="${bh:.1f}" rx="4" fill="var(--vs-s${c_idx})"/>')
		sb.writeln('  <text class="vs-muted" x="${bx + bar_w * 0.5:.1f}" y="${by - 6.0:.1f}" text-anchor="middle">${escape_xml(val_text)}</text>')
		lbl := if item.label.len > 14 { item.label[..13] + '..' } else { item.label }
		sb.writeln('  <text class="vs-label" x="${bx + bar_w * 0.5:.1f}" y="${pad_t + plot_h + 22.0:.1f}" text-anchor="middle">${escape_xml(lbl)}</text>')
	}
	sb.writeln('</svg>')
	return sb.str()
}
