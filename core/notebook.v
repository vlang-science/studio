module core

import json2
import strings

// CellKind categorizes the domain and visualization mode of a Studio notebook cell.
pub enum CellKind {
	markdown
	vsl_stats
	vsl_ode
	vtl_tensor
	vql_bloch
	vql_qec
	vdl_query
	vsciml_pinn
	vsim_cartpole
	viz_plot
	viz_pqc_report
	viz_ai_trace
}

// CellStatus tracks reactive dirty/clean execution state inside the notebook DAG.
pub enum CellStatus {
	dirty
	executed
	failed
}

// CellOutput stores bounded, integrity-hashed typed cell execution output.
pub struct CellOutput {
pub mut:
	mime          string
	text          string
	json_payload  string
	svg           string
	metrics       map[string]f64
	exec_ms       f64
	byte_len      int
	digest_sha256 string
}

// Cell represents a single node inside a reactive Studio notebook DAG.
pub struct Cell {
pub:
	id    string
	title string
	kind  CellKind = .markdown
pub mut:
	kernel     string
	depends_on []string
	params     map[string]string
	source     string
	status     CellStatus = .dirty
	output     CellOutput
	version    int = 1
}

// NotebookConfig configures creation of a new sandboxed Studio notebook.
@[params]
pub struct NotebookConfig {
pub:
	id          string        = 'notebook-01'
	title       string        = 'Vlang Science Studio Notebook'
	description string        = 'Deterministic sandboxed scientific notebook'
	policy      SandboxPolicy = default_sandbox_policy()
	metadata    map[string]string
}

// Notebook holds an acyclic reactive cell graph, its hard sandbox policy, and metadata.
pub struct Notebook {
pub:
	id             string
	schema_version string = 'vnb/1.0'
pub mut:
	title       string
	description string
	policy      SandboxPolicy
	cells       []Cell
	metadata    map[string]string
}

// new_notebook creates a validated Notebook enforcing `SandboxPolicy`.
pub fn new_notebook(cfg NotebookConfig) !Notebook {
	validate_policy(cfg.policy)!
	if cfg.id.trim_space().len == 0 {
		return error('core.new_notebook: notebook id must not be empty')
	}
	return Notebook{
		id:             cfg.id.trim_space()
		schema_version: 'vnb/1.0'
		title:          cfg.title
		description:    cfg.description
		policy:         cfg.policy
		cells:          []Cell{}
		metadata:       sorted_str_map(cfg.metadata)
	}
}

fn sorted_str_map(m map[string]string) map[string]string {
	mut keys := m.keys()
	keys.sort()
	mut out := map[string]string{}
	for k in keys {
		out[k] = m[k]
	}
	return out
}

fn sorted_f64_map(m map[string]f64) map[string]f64 {
	mut keys := m.keys()
	keys.sort()
	mut out := map[string]f64{}
	for k in keys {
		out[k] = m[k]
	}
	return out
}

fn (nb Notebook) cell_index(id string) int {
	for i, c in nb.cells {
		if c.id == id {
			return i
		}
	}
	return -1
}

// add_cell appends a cell after checking uniqueness, policy limits, and DAG acyclicity.
pub fn (mut nb Notebook) add_cell(cell Cell) ! {
	validate_policy(nb.policy)!
	cid := cell.id.trim_space()
	if cid.len == 0 {
		return error('core.add_cell: cell id must not be empty')
	}
	if nb.cell_index(cid) >= 0 {
		return error('core.add_cell: duplicate cell id `${cid}`')
	}
	if nb.cells.len + 1 > nb.policy.max_cells {
		return error('core.add_cell: adding `${cid}` exceeds policy.max_cells (${nb.policy.max_cells})')
	}
	for dep in cell.depends_on {
		if dep == cid {
			return error('core.add_cell: cell `${cid}` cannot depend on itself (cycle)')
		}
		if nb.cell_index(dep) < 0 {
			return error('core.add_cell: cell `${cid}` depends on unknown cell `${dep}`')
		}
	}
	validate_kernel_request(nb.policy, cell.kernel, nb.cells.len + 1, cell.params, cell.source)!

	mut clean_cell := Cell{
		id:         cid
		title:      cell.title
		kind:       cell.kind
		kernel:     cell.kernel.trim_space()
		depends_on: cell.depends_on.clone()
		params:     sorted_str_map(cell.params)
		source:     cell.source
		status:     .dirty
		output:     cell.output
		version:    if cell.version > 0 { cell.version } else { 1 }
	}
	nb.cells << clean_cell
	nb.topological_order() or {
		nb.cells.pop()
		return err
	}
}

// update_cell modifies a cell's parameters/source and invalidates it plus all transitive dependents.
pub fn (mut nb Notebook) update_cell(id string, params map[string]string, source string) ! {
	idx := nb.cell_index(id)
	if idx < 0 {
		return error('core.update_cell: unknown cell id `${id}`')
	}
	validate_kernel_request(nb.policy, nb.cells[idx].kernel, nb.cells.len, params, source)!
	nb.cells[idx].params = sorted_str_map(params)
	nb.cells[idx].source = source
	nb.cells[idx].version++
	nb.cells[idx].status = .dirty
	nb.invalidate_downstream(id)
}

// invalidate_downstream marks all transitive dependents of `root_id` as `.dirty`.
pub fn (mut nb Notebook) invalidate_downstream(root_id string) {
	mut queue := [root_id]
	mut visited := map[string]bool{}
	visited[root_id] = true
	for queue.len > 0 {
		curr := queue[0]
		queue = queue[1..]
		for i in 0 .. nb.cells.len {
			cid := nb.cells[i].id
			if cid in visited {
				continue
			}
			if curr in nb.cells[i].depends_on {
				nb.cells[i].status = .dirty
				visited[cid] = true
				queue << cid
			}
		}
	}
}

// topological_order returns cell IDs in valid deterministic execution order, or errors on cycles.
pub fn (nb Notebook) topological_order() ![]string {
	n := nb.cells.len
	if n == 0 {
		return []string{}
	}
	mut idx_by_id := map[string]int{}
	for i, c in nb.cells {
		if c.id in idx_by_id {
			return error('core.topological_order: duplicate cell id `${c.id}`')
		}
		idx_by_id[c.id] = i
	}
	mut indeg := []int{len: n}
	mut adj := [][]int{len: n}
	for i, c in nb.cells {
		mut seen_dep := map[string]bool{}
		for dep in c.depends_on {
			if dep == c.id {
				return error('core.topological_order: cycle detected at cell `${c.id}`')
			}
			dep_idx := idx_by_id[dep] or {
				return error('core.topological_order: cell `${c.id}` references missing dependency `${dep}`')
			}
			if dep !in seen_dep {
				seen_dep[dep] = true
				adj[dep_idx] << i
				indeg[i]++
			}
		}
	}

	mut ready := []int{}
	for i in 0 .. n {
		if indeg[i] == 0 {
			ready << i
		}
	}
	mut order := []string{cap: n}
	for ready.len > 0 {
		// Deterministic tie-breaking by insertion index (sorted ascending)
		ready.sort()
		u := ready[0]
		ready = ready[1..]
		order << nb.cells[u].id
		for v in adj[u] {
			indeg[v]--
			if indeg[v] == 0 {
				ready << v
			}
		}
	}
	if order.len != n {
		return error('core.topological_order: dependency cycle detected in notebook DAG')
	}
	return order
}

// dirty_cells returns IDs of cells currently marked `.dirty` in topological order.
pub fn (nb Notebook) dirty_cells() ![]string {
	order := nb.topological_order()!
	mut dirty := []string{}
	for cid in order {
		idx := nb.cell_index(cid)
		if idx >= 0 && nb.cells[idx].status == .dirty {
			dirty << cid
		}
	}
	return dirty
}

struct CellOutputDto {
	mime          string
	text          string
	json_payload  string
	svg           string
	metrics       map[string]f64
	exec_ms       f64
	byte_len      int
	digest_sha256 string
}

struct CellDto {
	id         string
	title      string
	kind       string
	kernel     string
	depends_on []string
	params     map[string]string
	source     string
	status     string
	output     CellOutputDto
	version    int
}

struct NotebookDto {
	id             string
	schema_version string
	title          string
	description    string
	policy         SandboxPolicy
	cells          []CellDto
	metadata       map[string]string
}

fn kind_to_string(k CellKind) string {
	return match k {
		.markdown { 'markdown' }
		.vsl_stats { 'vsl_stats' }
		.vsl_ode { 'vsl_ode' }
		.vtl_tensor { 'vtl_tensor' }
		.vql_bloch { 'vql_bloch' }
		.vql_qec { 'vql_qec' }
		.vdl_query { 'vdl_query' }
		.vsciml_pinn { 'vsciml_pinn' }
		.vsim_cartpole { 'vsim_cartpole' }
		.viz_plot { 'viz_plot' }
		.viz_pqc_report { 'viz_pqc_report' }
		.viz_ai_trace { 'viz_ai_trace' }
	}
}

fn kind_from_string(s string) !CellKind {
	return match s {
		'markdown' { .markdown }
		'vsl_stats' { .vsl_stats }
		'vsl_ode' { .vsl_ode }
		'vtl_tensor' { .vtl_tensor }
		'vql_bloch' { .vql_bloch }
		'vql_qec' { .vql_qec }
		'vdl_query' { .vdl_query }
		'vsciml_pinn' { .vsciml_pinn }
		'vsim_cartpole' { .vsim_cartpole }
		'viz_plot' { .viz_plot }
		'viz_pqc_report' { .viz_pqc_report }
		'viz_ai_trace' { .viz_ai_trace }
		else { return error('core.notebook_from_vnb_json: unknown CellKind `${s}`') }
	}
}

fn status_to_string(st CellStatus) string {
	return match st {
		.dirty { 'dirty' }
		.executed { 'executed' }
		.failed { 'failed' }
	}
}

fn status_from_string(s string) !CellStatus {
	return match s {
		'dirty', '' { .dirty }
		'executed' { .executed }
		'failed' { .failed }
		else { return error('core.notebook_from_vnb_json: unknown CellStatus `${s}`') }
	}
}

// to_vnb_json serializes the Notebook deterministically into the `.vnb.json` format.
pub fn (nb Notebook) to_vnb_json() string {
	mut cell_dtos := []CellDto{cap: nb.cells.len}
	for c in nb.cells {
		cell_dtos << CellDto{
			id:         c.id
			title:      c.title
			kind:       kind_to_string(c.kind)
			kernel:     c.kernel
			depends_on: c.depends_on.clone()
			params:     sorted_str_map(c.params)
			source:     c.source
			status:     status_to_string(c.status)
			output:     CellOutputDto{
				mime:          c.output.mime
				text:          c.output.text
				json_payload:  c.output.json_payload
				svg:           c.output.svg
				metrics:       sorted_f64_map(c.output.metrics)
				exec_ms:       c.output.exec_ms
				byte_len:      c.output.byte_len
				digest_sha256: c.output.digest_sha256
			}
			version:    c.version
		}
	}
	dto := NotebookDto{
		id:             nb.id
		schema_version: nb.schema_version
		title:          nb.title
		description:    nb.description
		policy:         nb.policy
		cells:          cell_dtos
		metadata:       sorted_str_map(nb.metadata)
	}
	return json2.encode(dto, prettify: true)
}

// notebook_from_vnb_json deserializes `.vnb.json` and enforces `SandboxPolicy`, DAG acyclicity, and bounds.
pub fn notebook_from_vnb_json(raw string) !Notebook {
	trimmed := raw.trim_space()
	if trimmed.len == 0 {
		return error('core.notebook_from_vnb_json: empty input')
	}
	if trimmed.len > 4 * 1024 * 1024 {
		return error('core.notebook_from_vnb_json: input exceeds 4 MiB limit')
	}
	dto := json2.decode[NotebookDto](trimmed) or {
		return error('core.notebook_from_vnb_json: invalid JSON: ${err}')
	}
	if dto.schema_version != 'vnb/1.0' {
		return error('core.notebook_from_vnb_json: unsupported schema_version `${dto.schema_version}`')
	}
	validate_policy(dto.policy)!
	mut nb := new_notebook(
		id:          dto.id
		title:       dto.title
		description: dto.description
		policy:      dto.policy
		metadata:    dto.metadata
	)!
	if dto.cells.len > dto.policy.max_cells {
		return error('core.notebook_from_vnb_json: cell count ${dto.cells.len} exceeds max_cells (${dto.policy.max_cells})')
	}
	for c in dto.cells {
		kind := kind_from_string(c.kind)!
		st := status_from_string(c.status)!
		validate_kernel_request(dto.policy, c.kernel, dto.cells.len, c.params, c.source)!
		nb.cells << Cell{
			id:         c.id.trim_space()
			title:      c.title
			kind:       kind
			kernel:     c.kernel.trim_space()
			depends_on: c.depends_on.clone()
			params:     sorted_str_map(c.params)
			source:     c.source
			status:     st
			output:     CellOutput{
				mime:          c.output.mime
				text:          c.output.text
				json_payload:  c.output.json_payload
				svg:           c.output.svg
				metrics:       sorted_f64_map(c.output.metrics)
				exec_ms:       c.output.exec_ms
				byte_len:      c.output.byte_len
				digest_sha256: c.output.digest_sha256
			}
			version:    if c.version > 0 { c.version } else { 1 }
		}
	}
	nb.topological_order()!
	return nb
}

// dag_summary returns a concise human-readable DAG summary string.
pub fn (nb Notebook) dag_summary() string {
	mut sb := strings.new_builder(256)
	sb.writeln('Notebook ${nb.id} (${nb.cells.len} cells, schema=${nb.schema_version})')
	for c in nb.cells {
		deps := if c.depends_on.len == 0 { 'root' } else { c.depends_on.join(',') }
		sb.writeln('  - ${c.id} [${c.kernel}] (${status_to_string(c.status)}) <- [${deps}]')
	}
	return sb.str()
}
