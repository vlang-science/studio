module desktop

import os
import vulpi.plugins.sql as vsql

fn init_platform_experiment_tracker(storage_dir string) !&ExperimentTracker {
	mut db_path := ':memory:'
	if storage_dir.trim_space().len > 0 {
		os.mkdir_all(storage_dir)!
		db_path = os.join_path(storage_dir, 'studio_experiments.sqlite')
	}
	mut db := vsql.connect(db_path)!
	db.migrate([
		vsql.Migration{
			version:     1
			description: 'create_studio_experiment_runs'
			sql_text:    'CREATE TABLE IF NOT EXISTS experiment_runs (id TEXT PRIMARY KEY, notebook_id TEXT NOT NULL, notebook_title TEXT NOT NULL, executed_count INTEGER NOT NULL, skipped_count INTEGER NOT NULL, total_ms REAL NOT NULL, timestamp_utc TEXT NOT NULL, metrics_json TEXT NOT NULL)'
		},
		vsql.Migration{
			version:     2
			description: 'create_studio_notebook_snapshots'
			sql_text:    'CREATE TABLE IF NOT EXISTS notebook_snapshots (id TEXT PRIMARY KEY, notebook_id TEXT NOT NULL, label TEXT NOT NULL, vnb_json TEXT NOT NULL, created_at TEXT NOT NULL)'
		},
	])!

	mut mgr := vsql.new_manager()
	mgr.set_policy(vsql.SqlPolicy{
		enforce:            true
		allowed_statements: ['studio:*']
	})
	mgr.register_database('studio', db)!
	mgr.register_statement('studio', vsql.NamedStatement{
		name:            'list_runs'
		sql_text:        'SELECT id, notebook_id, notebook_title, executed_count, skipped_count, total_ms, timestamp_utc, metrics_json FROM experiment_runs ORDER BY timestamp_utc DESC LIMIT 100'
		kind:            .query
		allow_from_page: true
		allowed_windows: [studio_window_name]
	})!
	mgr.register_statement('studio', vsql.NamedStatement{
		name:            'insert_run'
		sql_text:        'INSERT OR REPLACE INTO experiment_runs (id, notebook_id, notebook_title, executed_count, skipped_count, total_ms, timestamp_utc, metrics_json) VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
		kind:            .execute
		allow_from_page: true
		allowed_windows: [studio_window_name]
	})!
	mgr.register_statement('studio', vsql.NamedStatement{
		name:            'clear_runs'
		sql_text:        'DELETE FROM experiment_runs'
		kind:            .execute
		allow_from_page: true
		allowed_windows: [studio_window_name]
	})!
	mgr.register_statement('studio', vsql.NamedStatement{
		name:            'list_snapshots'
		sql_text:        'SELECT id, notebook_id, label, created_at FROM notebook_snapshots ORDER BY created_at DESC LIMIT 50'
		kind:            .query
		allow_from_page: true
		allowed_windows: [studio_window_name]
	})!
	mgr.register_statement('studio', vsql.NamedStatement{
		name:            'insert_snapshot'
		sql_text:        'INSERT OR REPLACE INTO notebook_snapshots (id, notebook_id, label, vnb_json, created_at) VALUES (?, ?, ?, ?, ?)'
		kind:            .execute
		allow_from_page: true
		allowed_windows: [studio_window_name]
	})!

	// Hydrate previously persisted runs into memory cache on startup.
	mut loaded := []ExperimentRun{}
	if rows := db.query_typed('SELECT id, notebook_id, notebook_title, executed_count, skipped_count, total_ms, timestamp_utc, metrics_json FROM experiment_runs ORDER BY timestamp_utc ASC LIMIT 200',
		[])
	{
		for row in rows {
			id_v := row.at(0) or { continue }
			nb_id_v := row.at(1) or { continue }
			nb_title_v := row.at(2) or { continue }
			exec_v := row.at(3) or { continue }
			skip_v := row.at(4) or { continue }
			ms_v := row.at(5) or { continue }
			ts_v := row.at(6) or { continue }
			met_v := row.at(7) or { continue }
			loaded << ExperimentRun{
				id:             id_v.as_text() or { '' }
				notebook_id:    nb_id_v.as_text() or { '' }
				notebook_title: nb_title_v.as_text() or { '' }
				executed_count: int(exec_v.as_int() or { 0 })
				skipped_count:  int(skip_v.as_int() or { 0 })
				total_ms:       ms_v.as_real() or { 0.0 }
				timestamp_utc:  ts_v.as_text() or { '' }
				metrics_json:   met_v.as_text() or { '{}' }
			}
		}
	}

	return &ExperimentTracker{
		db_path:     db_path
		sql_enabled: true
		runs:        loaded
		provider:    SqlBackend(mgr)
	}
}
