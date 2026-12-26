module desktop

import json2
import sync
import time

// SqlBackend abstracts host-declared named SQLite statements (implemented by `vulpi.plugins.sql.SqlManager` on Unix).
pub interface SqlBackend {
mut:
	run_named_query_json(db_alias string, stmt_name string, window string, params_json string) !string
	run_named_execute_json(db_alias string, stmt_name string, window string, params_json string) !string
	list_allowed_statements_json(db_alias string, window string) string
	applied_migrations_json(db_alias string, window string) !string
	close_all()
}

// ExperimentRun represents one persisted notebook or visual pipeline execution record.
pub struct ExperimentRun {
pub:
	id             string
	notebook_id    string
	notebook_title string
	executed_count int
	skipped_count  int
	total_ms       f64
	timestamp_utc  string
	metrics_json   string
}

// ExperimentTracker persists notebook/pipeline runs and snapshots using Vulpi `plugin-sql`
// (SQLite named statements + versioned migrations on Unix) with a pure-V fallback.
@[heap]
pub struct ExperimentTracker {
pub:
	db_path     string
	sql_enabled bool
mut:
	mu       &sync.Mutex = sync.new_mutex()
	runs     []ExperimentRun
	provider ?SqlBackend
}

// new_experiment_tracker opens or initializes the Studio Experiment & Run Tracker.
pub fn new_experiment_tracker(storage_dir string) !&ExperimentTracker {
	return init_platform_experiment_tracker(storage_dir)
}

// run_named_query runs an allowlisted host-declared SQL query by name.
pub fn (mut t ExperimentTracker) run_named_query(db_alias string, stmt_name string, window string, params_json string) !string {
	if mut prov := t.provider {
		return prov.run_named_query_json(db_alias, stmt_name, window, params_json)
	}
	return error('desktop.sql: SQLite backend not active')
}

// run_named_execute runs an allowlisted host-declared SQL mutation by name.
pub fn (mut t ExperimentTracker) run_named_execute(db_alias string, stmt_name string, window string, params_json string) !string {
	if mut prov := t.provider {
		return prov.run_named_execute_json(db_alias, stmt_name, window, params_json)
	}
	return error('desktop.sql: SQLite backend not active')
}

// list_statements_json returns the allowlisted named statements for `db_alias` and `window`.
pub fn (mut t ExperimentTracker) list_statements_json(db_alias string, window string) string {
	if mut prov := t.provider {
		return prov.list_allowed_statements_json(db_alias, window)
	}
	return '[]'
}

// applied_migrations_json returns the applied SQLite schema migrations as JSON.
pub fn (mut t ExperimentTracker) applied_migrations_json(db_alias string, window string) !string {
	if mut prov := t.provider {
		return prov.applied_migrations_json(db_alias, window)
	}
	return '[]'
}

// record_run stores an experiment run in SQLite (when enabled) and the in-memory ring buffer.
pub fn (mut t ExperimentTracker) record_run(notebook_id string, notebook_title string, executed_count int, skipped_count int, total_ms f64, metrics_json string) ExperimentRun {
	now := time.utc()
	run := ExperimentRun{
		id:             'exp-${now.unix_milli()}-${t.runs.len + 1}'
		notebook_id:    notebook_id
		notebook_title: notebook_title
		executed_count: executed_count
		skipped_count:  skipped_count
		total_ms:       total_ms
		timestamp_utc:  now.format_rfc3339()
		metrics_json:   if metrics_json.trim_space().len > 0 { metrics_json } else { '{}' }
	}
	t.mu.lock()
	t.runs << run
	if t.runs.len > 250 {
		t.runs = t.runs[t.runs.len - 250..].clone()
	}
	t.mu.unlock()
	if mut prov := t.provider {
		params := json2.encode([
			run.id,
			run.notebook_id,
			run.notebook_title,
			'${run.executed_count}',
			'${run.skipped_count}',
			'${run.total_ms:.4f}',
			run.timestamp_utc,
			run.metrics_json,
		])
		prov.run_named_execute_json('studio', 'insert_run', studio_window_name, params) or {}
	}
	return run
}

// list_runs returns recorded experiment runs newest-last.
pub fn (mut t ExperimentTracker) list_runs() []ExperimentRun {
	t.mu.lock()
	defer { t.mu.unlock() }
	return t.runs.clone()
}

// clear_runs clears stored experiment runs from memory and SQLite (when enabled).
pub fn (mut t ExperimentTracker) clear_runs() {
	t.mu.lock()
	t.runs = []ExperimentRun{}
	t.mu.unlock()
	if mut prov := t.provider {
		prov.run_named_execute_json('studio', 'clear_runs', studio_window_name, '[]') or {}
	}
}

// close shuts down any open database connections cleanly.
pub fn (mut t ExperimentTracker) close() {
	if mut prov := t.provider {
		prov.close_all()
	}
}
