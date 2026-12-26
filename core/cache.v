module core

import cache
import crypto.sha256
import strings
import time

// CacheStats reports cumulative hits and misses for a `CellOutputCache`.
pub struct CacheStats {
pub:
	hits   u64
	misses u64
}

// CellOutputCache provides a capacity-bounded deterministic LRU cache of executed
// `CellOutput` values backed by V stdlib `vlib/cache`.
pub struct CellOutputCache {
mut:
	lru    cache.Lru[string, CellOutput]
	hits   u64
	misses u64
}

// new_cell_output_cache creates a capacity-bounded LRU cache holding up to `capacity` cell outputs.
pub fn new_cell_output_cache(capacity int) !CellOutputCache {
	if capacity <= 0 {
		return error('core.new_cell_output_cache: capacity must be positive')
	}
	return CellOutputCache{
		lru: cache.new_lru[string, CellOutput](capacity)
	}
}

// cell_cache_key computes a deterministic SHA-256 cache key from a cell's kernel, source, sorted params, and upstream digests.
pub fn cell_cache_key(cell Cell, upstream map[string]CellOutput) string {
	mut sb := strings.new_builder(256)
	sb.write_string(cell.kernel)
	sb.write_string('\x00')
	sb.write_string(cell.title)
	sb.write_string('\x00')
	sb.write_string(cell.source)
	sb.write_string('\x00')
	mut pkeys := cell.params.keys()
	pkeys.sort()
	for k in pkeys {
		sb.write_string(k)
		sb.write_string('=')
		sb.write_string(cell.params[k])
		sb.write_string('\x1f')
	}
	sb.write_string('\x00')
	mut ukeys := upstream.keys()
	ukeys.sort()
	for k in ukeys {
		sb.write_string(k)
		sb.write_string(':')
		sb.write_string(upstream[k].digest_sha256)
		sb.write_string('\x1f')
	}
	return sha256.hexhash(sb.str())
}

// get looks up a cached cell output by key and updates hit/miss statistics.
pub fn (mut c CellOutputCache) get(key string) ?CellOutput {
	if out := c.lru.get(key) {
		c.hits++
		return out
	}
	c.misses++
	return none
}

// put stores a deterministic cell output in the LRU cache.
pub fn (mut c CellOutputCache) put(key string, output CellOutput) {
	c.lru.put(key, output)
}

// len returns the number of entries currently held in the cache.
pub fn (c &CellOutputCache) len() int {
	return c.lru.len()
}

// stats returns cumulative hit and miss counters for this cache.
pub fn (c &CellOutputCache) stats() CacheStats {
	return CacheStats{
		hits:   c.hits
		misses: c.misses
	}
}

// run_notebook_cached executes dirty (or all) cells in topological order under `SandboxPolicy`,
// reusing deterministic outputs from `out_cache` when inputs and upstream digests match.
pub fn run_notebook_cached(mut nb Notebook, only_dirty bool, mut out_cache CellOutputCache) !ExecutionSummary {
	validate_policy(nb.policy)!
	if nb.cells.len > nb.policy.max_cells {
		return error('sandbox: notebook has ${nb.cells.len} cells > max_cells (${nb.policy.max_cells})')
	}
	order := nb.topological_order()!
	sw := time.new_stopwatch()
	mut executed := []string{}
	mut skipped := []string{}
	mut outputs := map[string]CellOutput{}

	for cid in order {
		idx := nb.cell_index(cid)
		if idx < 0 {
			continue
		}
		if only_dirty && nb.cells[idx].status == .executed {
			outputs[cid] = nb.cells[idx].output
			skipped << cid
			continue
		}
		mut upstream := map[string]CellOutput{}
		for dep in nb.cells[idx].depends_on {
			if dep in outputs {
				upstream[dep] = outputs[dep]
			} else {
				dep_idx := nb.cell_index(dep)
				if dep_idx >= 0 {
					upstream[dep] = nb.cells[dep_idx].output
				}
			}
		}
		key := cell_cache_key(nb.cells[idx], upstream)
		if cached := out_cache.get(key) {
			nb.cells[idx].output = cached
			nb.cells[idx].status = .executed
			outputs[cid] = cached
			skipped << cid
			continue
		}
		res := execute_cell(nb.cells[idx], upstream, nb.policy) or {
			nb.cells[idx].status = .failed
			return err
		}
		out_cache.put(key, res)
		nb.cells[idx].output = res
		nb.cells[idx].status = .executed
		outputs[cid] = res
		executed << cid
	}

	return ExecutionSummary{
		executed_cells: executed
		skipped_cells:  skipped
		total_ms:       f64(sw.elapsed().microseconds()) / 1000.0
	}
}
