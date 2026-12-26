module core

import sync
import time

// CancellationToken provides thread-safe cooperative cancellation for reactive notebook runs.
@[heap]
pub struct CancellationToken {
mut:
	mu        &sync.Mutex = sync.new_mutex()
	cancelled bool
}

// new_cancellation_token creates an active, uncancelled `CancellationToken`.
pub fn new_cancellation_token() &CancellationToken {
	return &CancellationToken{}
}

// cancel marks the token cancelled so in-flight DAG waves stop cleanly before starting new cells.
pub fn (mut t CancellationToken) cancel() {
	t.mu.lock()
	t.cancelled = true
	t.mu.unlock()
}

// is_cancelled reports whether cancellation has been requested.
pub fn (mut t CancellationToken) is_cancelled() bool {
	t.mu.lock()
	c := t.cancelled
	t.mu.unlock()
	return c
}

// ProgressEvent describes one reactive DAG execution progress update (compatible with HTTP SSE and Vulpi ipc.Channel).
pub struct ProgressEvent {
pub:
	notebook_id string
	cell_id     string
	wave        int
	total_waves int
	completed   int
	total       int
	status      string
	elapsed_ms  f64
	message     string
}

// ProgressCallback receives streaming `ProgressEvent` notifications during parallel DAG runs.
pub type ProgressCallback = fn (ev ProgressEvent)

// ParallelRunConfig configures parallel DAG execution with optional cancellation and progress streaming.
@[params]
pub struct ParallelRunConfig {
pub:
	only_dirty  bool               = true
	cancel      &CancellationToken = unsafe { nil }
	on_progress ProgressCallback   = unsafe { nil }
}

// dag_levels partitions a validated notebook DAG into deterministic parallel execution waves.
// Cells within the same wave share zero dependencies with each other and may execute concurrently.
pub fn dag_levels(nb Notebook) ![][]string {
	order := nb.topological_order()!
	if order.len == 0 {
		return [][]string{}
	}
	mut depth_by_id := map[string]int{}
	mut max_depth := 0
	for cid in order {
		idx := nb.cell_index(cid)
		if idx < 0 {
			continue
		}
		mut d := 0
		for dep in nb.cells[idx].depends_on {
			dep_d := depth_by_id[dep] or { 0 }
			if dep_d + 1 > d {
				d = dep_d + 1
			}
		}
		depth_by_id[cid] = d
		if d > max_depth {
			max_depth = d
		}
	}
	mut waves := [][]string{len: max_depth + 1}
	for cid in order {
		d := depth_by_id[cid] or { 0 }
		waves[d] << cid
	}
	return waves
}

struct CellWaveOutcome {
	cid    string
	idx    int
	output CellOutput
}

// run_notebook_parallel executes independent cells within each DAG wave concurrently via `sync.with_task_group`,
// emitting progress events and honoring cooperative `CancellationToken` checks under `SandboxPolicy`.
pub fn run_notebook_parallel(mut nb Notebook, cfg ParallelRunConfig) !ExecutionSummary {
	validate_policy(nb.policy)!
	if nb.cells.len > nb.policy.max_cells {
		return error('sandbox: notebook has ${nb.cells.len} cells > max_cells (${nb.policy.max_cells})')
	}
	waves := dag_levels(nb)!
	sw := time.new_stopwatch()
	mut executed := []string{}
	mut skipped := []string{}
	mut outputs := map[string]CellOutput{}
	total_cells := nb.cells.len
	mut completed := 0

	for wave_idx, wave in waves {
		if cfg.cancel != unsafe { nil } && cfg.cancel.is_cancelled() {
			return error('core.run_notebook_parallel: execution cancelled before wave ${wave_idx}')
		}
		mut runnable_ids := []string{}
		for cid in wave {
			idx := nb.cell_index(cid)
			if idx < 0 {
				continue
			}
			if cfg.only_dirty && nb.cells[idx].status == .executed {
				outputs[cid] = nb.cells[idx].output
				skipped << cid
				completed++
				continue
			}
			runnable_ids << cid
		}
		if runnable_ids.len == 0 {
			continue
		}

		// Snapshot immutable cell + upstream inputs for this wave before fanning out.
		mut wave_cells := []Cell{cap: runnable_ids.len}
		mut wave_indices := []int{cap: runnable_ids.len}
		mut wave_upstreams := []map[string]CellOutput{cap: runnable_ids.len}
		for cid in runnable_ids {
			idx := nb.cell_index(cid)
			mut up := map[string]CellOutput{}
			for dep in nb.cells[idx].depends_on {
				if dep in outputs {
					up[dep] = outputs[dep]
				} else {
					dep_idx := nb.cell_index(dep)
					if dep_idx >= 0 {
						up[dep] = nb.cells[dep_idx].output
					}
				}
			}
			wave_cells << nb.cells[idx]
			wave_indices << idx
			wave_upstreams << up
		}

		policy := nb.policy
		if runnable_ids.len == 1 {
			c := wave_cells[0]
			idx := wave_indices[0]
			if cfg.on_progress != unsafe { nil } {
				cfg.on_progress(ProgressEvent{
					notebook_id: nb.id
					cell_id:     c.id
					wave:        wave_idx
					total_waves: waves.len
					completed:   completed
					total:       total_cells
					status:      'running'
					elapsed_ms:  f64(sw.elapsed().microseconds()) / 1000.0
					message:     'Executing ${c.id} (${c.kernel})'
				})
			}
			res := execute_cell(c, wave_upstreams[0], policy) or {
				nb.cells[idx].status = .failed
				return err
			}
			nb.cells[idx].output = res
			nb.cells[idx].status = .executed
			outputs[c.id] = res
			executed << c.id
			completed++
			if cfg.on_progress != unsafe { nil } {
				cfg.on_progress(ProgressEvent{
					notebook_id: nb.id
					cell_id:     c.id
					wave:        wave_idx
					total_waves: waves.len
					completed:   completed
					total:       total_cells
					status:      'executed'
					elapsed_ms:  res.exec_ms
					message:     'Completed ${c.id}'
				})
			}
			continue
		}

		outcomes := sync.with_task_group[CellWaveOutcome](fn [wave_cells, wave_indices, wave_upstreams, policy, cfg] (mut group sync.TaskGroup[CellWaveOutcome]) ! {
			for k in 0 .. wave_cells.len {
				c := wave_cells[k]
				idx := wave_indices[k]
				up := wave_upstreams[k]
				group.spawn(fn [c, idx, up, policy, cfg] () !CellWaveOutcome {
					if cfg.cancel != unsafe { nil } && cfg.cancel.is_cancelled() {
						return error('core.run_notebook_parallel: cancelled cell ${c.id}')
					}
					out := execute_cell(c, up, policy)!
					return CellWaveOutcome{
						cid:    c.id
						idx:    idx
						output: out
					}
				})!
			}
		}) or {
			for idx in wave_indices {
				if nb.cells[idx].status != .executed {
					nb.cells[idx].status = .failed
				}
			}
			return err
		}

		for item in outcomes {
			nb.cells[item.idx].output = item.output
			nb.cells[item.idx].status = .executed
			outputs[item.cid] = item.output
			executed << item.cid
			completed++
			if cfg.on_progress != unsafe { nil } {
				cfg.on_progress(ProgressEvent{
					notebook_id: nb.id
					cell_id:     item.cid
					wave:        wave_idx
					total_waves: waves.len
					completed:   completed
					total:       total_cells
					status:      'executed'
					elapsed_ms:  item.output.exec_ms
					message:     'Completed ${item.cid} (wave ${wave_idx + 1}/${waves.len})'
				})
			}
		}
	}

	return ExecutionSummary{
		executed_cells: executed
		skipped_cells:  skipped
		total_ms:       f64(sw.elapsed().microseconds()) / 1000.0
	}
}
