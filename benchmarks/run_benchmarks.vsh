#!/usr/bin/env -S v run

// Run Vlang Science Studio single-core -prod benchmarks and pure-V JSON baseline.
import json2
import os
import time

struct BenchCell {
	id         string
	kernel     string
	depends_on []string
}

struct BenchNotebook {
	id             string
	schema_version string
	cells          []BenchCell
}

fn run_process(exe string, args []string, cwd string, extra_env map[string]string) !int {
	mut p := os.new_process(exe)
	p.set_args(args)
	if cwd.len > 0 {
		p.set_work_folder(cwd)
	}
	if extra_env.len > 0 {
		mut env_map := os.environ()
		for k, v in extra_env {
			env_map[k] = v
		}
		p.set_environment(env_map)
	}
	p.run()
	p.wait()
	code := p.code
	p.close()
	return code
}

fn main() {
	studio_root := os.dir(os.dir(os.real_path(@FILE)))
	vmod_root := os.dir(studio_root)
	bench_v := os.join_path(studio_root, 'benchmarks', 'studio_bench.v')

	tmp_dir := os.join_path(os.temp_dir(), 'studio_bench_${os.getpid()}')
	os.mkdir_all(tmp_dir) or {
		eprintln('error: failed to create temp dir ${tmp_dir}: ${err}')
		exit(1)
	}
	defer {
		os.rmdir_all(tmp_dir) or {}
	}

	bin_path := os.join_path(tmp_dir, 'studio_bench.bin')
	v_args := ['-no-parallel', '-prod', '-cc', 'gcc', '-cflags', '-fno-lto', '-o', bin_path, bench_v]

	is_ci := os.getenv('CI') != ''
	flock_exe := os.find_abs_path_of_executable('flock') or { '' }
	systemd_exe := os.find_abs_path_of_executable('systemd-run') or { '' }
	v_exe := os.find_abs_path_of_executable('v') or {
		eprintln('error: v executable not found in PATH')
		exit(1)
	}

	mut build_code := 0
	if !is_ci && flock_exe.len > 0 && systemd_exe.len > 0 {
		mut cmd_args := [
			'/tmp/vlang_science_v.lock',
			systemd_exe,
			'--user',
			'--scope',
			'--quiet',
			'-p',
			'MemoryMax=2G',
			'-p',
			'MemorySwapMax=0',
			'-p',
			'CPUQuota=150%',
			'/usr/bin/env',
			'VJOBS=1',
			'VMODULES=${vmod_root}',
			v_exe,
		]
		cmd_args << v_args
		build_code = run_process(flock_exe, cmd_args, vmod_root, map[string]string{}) or {
			eprintln('error: build failed: ${err}')
			exit(1)
		}
	} else {
		build_code = run_process(v_exe, v_args, vmod_root, {
			'VJOBS':    '1'
			'VMODULES': vmod_root
		}) or {
			eprintln('error: build failed: ${err}')
			exit(1)
		}
	}
	if build_code != 0 {
		exit(build_code)
	}

	mut bench_args := os.args[1..].clone()
	if is_ci && '--smoke' !in bench_args {
		bench_args << '--smoke'
	}

	taskset_exe := os.find_abs_path_of_executable('taskset') or { '' }
	mut run_exe := bin_path
	mut run_args := bench_args.clone()
	if taskset_exe.len > 0 {
		run_exe = taskset_exe
		mut pinned := ['-c', '0', bin_path]
		pinned << bench_args
		run_args = pinned.clone()
	}
	run_code := run_process(run_exe, run_args, '', map[string]string{}) or {
		eprintln('error: benchmark execution failed: ${err}')
		exit(1)
	}
	if run_code != 0 {
		exit(run_code)
	}

	// Pure-V stdlib json2.decode baseline for 64-cell .vnb.json comparison
	mut cells := []BenchCell{cap: 64}
	for i in 0 .. 64 {
		deps := if i > 0 { ['c_${i - 1}'] } else { []string{} }
		cells << BenchCell{
			id:         'c_${i}'
			kernel:     'markdown.render'
			depends_on: deps
		}
	}
	sample := json2.encode(BenchNotebook{
		id:             'bench-64'
		schema_version: 'vnb/1.0'
		cells:          cells
	})
	for _ in 0 .. 5 {
		_ = json2.decode[BenchNotebook](sample) or { panic(err) }
	}
	iters := if '--smoke' in bench_args { 20 } else { 200 }
	sw := time.new_stopwatch()
	for _ in 0 .. iters {
		_ = json2.decode[BenchNotebook](sample) or { panic(err) }
	}
	elapsed_ms := f64(sw.elapsed().nanoseconds()) / 1e6
	per_op := elapsed_ms / f64(iters)
	ops_per_sec := f64(iters) / (elapsed_ms / 1000.0)
	println('v_json2_decode_64:     ${per_op:.4f} ms/op (${ops_per_sec:.0f} ops/s)')
}
