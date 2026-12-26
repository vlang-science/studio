module core

import json2
import strings

struct IpynbMetadataDto {
	studio_id          string
	studio_title       string
	studio_description string
	studio_schema      string
	kernelspec         IpynbKernelspecDto
}

struct IpynbKernelspecDto {
	display_name string = 'Vlang Science Studio'
	language     string = 'v'
	name         string = 'vlang-science-studio'
}

struct IpynbCellMetadataDto {
	studio_id         string
	studio_title      string
	studio_kind       string
	studio_kernel     string
	studio_depends_on []string
	studio_params     map[string]string
}

struct IpynbOutputDto {
	output_type string
	data        map[string][]string
}

struct IpynbCellDto {
	cell_type string
	metadata  IpynbCellMetadataDto
	source    []string
	outputs   []IpynbOutputDto
}

struct IpynbNotebookDto {
	nbformat       int = 4
	nbformat_minor int = 5
	metadata       IpynbMetadataDto
	cells          []IpynbCellDto
}

fn split_source_lines(src string) []string {
	if src == '' {
		return []string{}
	}
	raw := src.split('\n')
	mut out := []string{cap: raw.len}
	for i, line in raw {
		if i + 1 < raw.len {
			out << '${line}\n'
		} else if line.len > 0 {
			out << line
		}
	}
	return out
}

// notebook_to_ipynb exports a reactive Studio `Notebook` as a Jupyter nbformat v4.5 `.ipynb` JSON document.
pub fn notebook_to_ipynb(nb Notebook) string {
	mut cells := []IpynbCellDto{cap: nb.cells.len}
	for c in nb.cells {
		is_md := c.kernel == 'markdown.render'
		cell_type := if is_md { 'markdown' } else { 'code' }
		mut src := c.source
		if !is_md && src.trim_space().len == 0 {
			src = '// studio:kernel=${c.kernel}\n// params=${json2.encode(sorted_str_map(c.params))}'
		}
		mut outputs := []IpynbOutputDto{}
		if !is_md && (c.output.text.len > 0 || c.output.svg.len > 0) {
			mut data := map[string][]string{}
			if c.output.text.len > 0 {
				data['text/plain'] = split_source_lines(c.output.text)
			}
			if c.output.svg.len > 0 {
				data['image/svg+xml'] = split_source_lines(c.output.svg)
			}
			outputs << IpynbOutputDto{
				output_type: 'display_data'
				data:        data
			}
		}
		cells << IpynbCellDto{
			cell_type: cell_type
			metadata:  IpynbCellMetadataDto{
				studio_id:         c.id
				studio_title:      c.title
				studio_kind:       kind_to_string(c.kind)
				studio_kernel:     c.kernel
				studio_depends_on: c.depends_on.clone()
				studio_params:     sorted_str_map(c.params)
			}
			source:    split_source_lines(src)
			outputs:   outputs
		}
	}
	dto := IpynbNotebookDto{
		nbformat:       4
		nbformat_minor: 5
		metadata:       IpynbMetadataDto{
			studio_id:          nb.id
			studio_title:       nb.title
			studio_description: nb.description
			studio_schema:      nb.schema_version
			kernelspec:         IpynbKernelspecDto{}
		}
		cells:          cells
	}
	return json2.encode(dto, prettify: true)
}

fn join_ipynb_source(val json2.Any) string {
	match val {
		string {
			return val
		}
		[]json2.Any {
			mut sb := strings.new_builder(128)
			for item in val {
				sb.write_string(item.str())
			}
			return sb.str()
		}
		else {
			return val.str()
		}
	}
}

// notebook_from_ipynb imports a Jupyter `.ipynb` (nbformat v4) document strictly under `SandboxPolicy`.
// Declarative Studio kernel cells are restored directly; arbitrary code cells are safely converted
// into read-only Markdown code documentation cells so zero arbitrary code execution ever occurs.
pub fn notebook_from_ipynb(raw string, policy SandboxPolicy) !Notebook {
	validate_policy(policy)!
	trimmed := raw.trim_space()
	if trimmed.len == 0 {
		return error('core.notebook_from_ipynb: empty input')
	}
	if trimmed.len > 4 * 1024 * 1024 {
		return error('core.notebook_from_ipynb: input exceeds 4 MiB limit')
	}
	parsed := json2.decode[json2.Any](trimmed) or {
		return error('core.notebook_from_ipynb: invalid JSON: ${err}')
	}
	root := parsed.as_map()
	nbformat := (root['nbformat'] or { json2.Any(0) }).int()
	if nbformat < 4 {
		return error('core.notebook_from_ipynb: unsupported nbformat ${nbformat} (expected >= 4)')
	}
	meta := (root['metadata'] or { json2.Any(map[string]json2.Any{}) }).as_map()
	nb_id := (meta['studio_id'] or { json2.Any('imported-ipynb') }).str()
	nb_title := (meta['studio_title'] or { json2.Any('Imported Jupyter Notebook') }).str()
	nb_desc := (meta['studio_description'] or {
		json2.Any('Imported safely from Jupyter .ipynb under Studio SandboxPolicy')
	}).str()

	mut nb := new_notebook(
		id:          if nb_id.trim_space().len > 0 { nb_id.trim_space() } else { 'imported-ipynb' }
		title:       nb_title
		description: nb_desc
		policy:      policy
		metadata:    {
			'imported_from': 'ipynb'
		}
	)!

	raw_cells := (root['cells'] or { json2.Any([]json2.Any{}) }).as_array()
	if raw_cells.len > policy.max_cells {
		return error('core.notebook_from_ipynb: cell count ${raw_cells.len} exceeds max_cells (${policy.max_cells})')
	}

	mut seen_ids := map[string]bool{}
	for idx, c_any in raw_cells {
		cm := c_any.as_map()
		cell_type := (cm['cell_type'] or { json2.Any('markdown') }).str()
		cmeta := (cm['metadata'] or { json2.Any(map[string]json2.Any{}) }).as_map()
		raw_id := (cmeta['studio_id'] or { json2.Any('cell_${idx + 1}') }).str().trim_space()
		cid := if raw_id.len > 0 && raw_id !in seen_ids { raw_id } else { 'cell_${idx + 1}' }
		seen_ids[cid] = true
		title := (cmeta['studio_title'] or { json2.Any('Cell ${idx + 1}') }).str()
		src := join_ipynb_source(cm['source'] or { json2.Any('') })

		studio_kernel := (cmeta['studio_kernel'] or { json2.Any('') }).str().trim_space()
		mut params := map[string]string{}
		if p_any := cmeta['studio_params'] {
			for k, v in p_any.as_map() {
				params[k] = v.str()
			}
		}
		mut deps := []string{}
		if d_any := cmeta['studio_depends_on'] {
			for d in d_any.as_array() {
				ds := d.str().trim_space()
				if ds.len > 0 {
					deps << ds
				}
			}
		}

		if studio_kernel.len > 0 && is_registered_kernel(studio_kernel) {
			kind := cell_kind_from_kernel(studio_kernel)!
			clean_src := if studio_kernel == 'markdown.render' { src } else { '' }
			nb.add_cell(Cell{
				id:         cid
				title:      title
				kind:       kind
				kernel:     studio_kernel
				depends_on: deps
				params:     params
				source:     clean_src
			})!
		} else if cell_type == 'markdown' {
			nb.add_cell(Cell{
				id:     cid
				title:  title
				kind:   .markdown
				kernel: 'markdown.render'
				source: src
			})!
		} else {
			// Sandbox invariant: arbitrary foreign Jupyter code cells are imported as read-only prose.
			safe_note := 'Imported read-only Jupyter code cell (arbitrary execution disabled by SandboxPolicy):\n\n${src.replace('`', "'")}'
			nb.add_cell(Cell{
				id:     cid
				title:  '${title} (Read-Only Import)'
				kind:   .markdown
				kernel: 'markdown.render'
				source: safe_note
			})!
		}
	}
	return nb
}
