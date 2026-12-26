module desktop

fn init_platform_experiment_tracker(storage_dir string) !&ExperimentTracker {
	return &ExperimentTracker{
		db_path:     storage_dir
		sql_enabled: false
		runs:        []ExperimentRun{}
		provider:    none
	}
}
