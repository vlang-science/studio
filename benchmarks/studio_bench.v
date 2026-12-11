module main

import os
import time
import studio.core
import studio.viz

fn build_64_cell_dag() !core.Notebook {
	mut nb := core.new_notebook(id: 'bench-64', title: '64-Cell DAG Benchmark')!
	nb.add_cell(core.Cell{
		id:     'root'
		kind:   .markdown
		kernel: 'markdown.render'
		source: 'root'
	})!
	for i in 1 .. 64 {
		prev := if i == 1 { 'root' } else { 'c_${i - 1}' }
		nb.add_cell(core.Cell{
			id:         'c_${i}'
			kind:       .markdown
			kernel:     'markdown.render'
			depends_on: [prev]
			source:     'step ${i}'
		})!
	}
	return nb
}

fn main() {
	smoke := '--smoke' in os.args
	iters := if smoke { 20 } else { 200 }

	mut nb := build_64_cell_dag() or { panic(err) }
	// Warm-up
	for _ in 0 .. 5 {
		_ = nb.topological_order() or { panic(err) }
	}

	sw_topo := time.new_stopwatch()
	for _ in 0 .. iters {
		order := nb.topological_order() or { panic(err) }
		if order.len != 64 {
			panic('unexpected order length')
		}
	}
	topo_ms := f64(sw_topo.elapsed().microseconds()) / 1000.0

	sw_inv := time.new_stopwatch()
	for _ in 0 .. iters {
		nb.invalidate_downstream('root')
	}
	inv_ms := f64(sw_inv.elapsed().microseconds()) / 1000.0

	vnb := nb.to_vnb_json()
	sw_ser := time.new_stopwatch()
	for _ in 0 .. iters {
		parsed := core.notebook_from_vnb_json(vnb) or { panic(err) }
		if parsed.cells.len != 64 {
			panic('unexpected parsed cell count')
		}
	}
	ser_ms := f64(sw_ser.elapsed().microseconds()) / 1000.0

	mut xs := []f64{len: 64}
	mut ys := []f64{len: 64}
	for i in 0 .. 64 {
		xs[i] = f64(i) * 0.1
		ys[i] = f64(i % 11) * 0.5
	}
	series := [viz.LineSeries{
		name:        'signal'
		xs:          xs
		ys:          ys
		color_index: 0
	}]
	_ = viz.render_line_plot_svg(series, viz.PlotConfig{}) or { panic(err) }
	sw_svg := time.new_stopwatch()
	for _ in 0 .. iters {
		svg := viz.render_line_plot_svg(series, viz.PlotConfig{}) or { panic(err) }
		if svg.len == 0 {
			panic('empty svg')
		}
	}
	svg_ms := f64(sw_svg.elapsed().microseconds()) / 1000.0

	println('=== Studio Benchmark (iters=${iters}, smoke=${smoke}) ===')
	println('dag_topo_sort_64:      ${topo_ms / f64(iters):.4f} ms/op (${f64(iters) / (topo_ms / 1000.0):.0f} ops/s)')
	println('dag_invalidate_64:     ${inv_ms / f64(iters):.4f} ms/op (${f64(iters) / (inv_ms / 1000.0):.0f} ops/s)')
	println('vnb_json_parse_64:     ${ser_ms / f64(iters):.4f} ms/op (${f64(iters) / (ser_ms / 1000.0):.0f} ops/s)')
	println('svg_line_plot_64pts:   ${svg_ms / f64(iters):.4f} ms/op (${f64(iters) / (svg_ms / 1000.0):.0f} ops/s)')
}
