module core

import x.secret

// max_allowed_cells_cap is the hard upper bound on cells per sandboxed notebook.
pub const max_allowed_cells_cap = 256

// max_allowed_output_bytes_cap is the hard upper bound (16 MiB) on cell outputs.
pub const max_allowed_output_bytes_cap = 16 * 1024 * 1024

// max_allowed_timeout_ms_cap is the hard upper bound (60 s) on per-cell timeout budgets.
pub const max_allowed_timeout_ms_cap = 60_000

// SandboxPolicy defines mandatory hard sandbox constraints for notebook execution.
pub struct SandboxPolicy {
pub:
	allow_shell             bool
	allow_network           bool
	allow_arbitrary_codegen bool
	max_cells               int = 64
	max_output_bytes        int = 1_048_576
	timeout_ms              int = 5000
	allowed_kernels         []string
}

// default_sandbox_policy returns the canonical hard-sandboxed Studio execution policy.
pub fn default_sandbox_policy() SandboxPolicy {
	return SandboxPolicy{
		allow_shell:             false
		allow_network:           false
		allow_arbitrary_codegen: false
		max_cells:               64
		max_output_bytes:        1_048_576
		timeout_ms:              5000
		allowed_kernels:         []string{}
	}
}

// validate_policy enforces non-negotiable Studio sandbox invariants.
pub fn validate_policy(policy SandboxPolicy) ! {
	if policy.allow_shell {
		return error('sandbox: allow_shell=true is strictly forbidden')
	}
	if policy.allow_network {
		return error('sandbox: allow_network=true is strictly forbidden')
	}
	if policy.allow_arbitrary_codegen {
		return error('sandbox: allow_arbitrary_codegen=true is strictly forbidden')
	}
	if policy.max_cells <= 0 || policy.max_cells > max_allowed_cells_cap {
		return error('sandbox: max_cells ${policy.max_cells} out of bounds [1, ${max_allowed_cells_cap}]')
	}
	if policy.max_output_bytes <= 0 || policy.max_output_bytes > max_allowed_output_bytes_cap {
		return error('sandbox: max_output_bytes ${policy.max_output_bytes} out of bounds [1, ${max_allowed_output_bytes_cap}]')
	}
	if policy.timeout_ms <= 0 || policy.timeout_ms > max_allowed_timeout_ms_cap {
		return error('sandbox: timeout_ms ${policy.timeout_ms} out of bounds [1, ${max_allowed_timeout_ms_cap}]')
	}
}

const forbidden_kernel_names = [
	'shell',
	'sh',
	'bash',
	'zsh',
	'exec',
	'system',
	'os.system',
	'os.execute',
	'v_run',
	'v.run',
	'eval',
	'codegen',
	'arbitrary_codegen',
	'http_fetch',
	'net.http',
]

const forbidden_param_patterns = [
	'os.system',
	'os.execute',
	'$(',
	'`',
	'../',
	'..\\',
	'http://',
	'https://',
	'file://',
	'<script',
]

// validate_kernel_request validates a kernel execution request against `SandboxPolicy`.
pub fn validate_kernel_request(policy SandboxPolicy, kernel_id string, cell_count int, params map[string]string, source string) ! {
	validate_policy(policy)!
	if cell_count > policy.max_cells {
		return error('sandbox: cell count ${cell_count} exceeds max_cells (${policy.max_cells})')
	}
	k := kernel_id.trim_space()
	if k.len == 0 {
		return error('sandbox: kernel identifier must not be empty')
	}
	k_lower := k.to_lower()
	if k_lower in forbidden_kernel_names {
		return error('sandbox: kernel `${k}` is prohibited under SandboxPolicy')
	}
	if policy.allowed_kernels.len > 0 && k !in policy.allowed_kernels {
		return error('sandbox: kernel `${k}` is not in policy.allowed_kernels')
	}
	if source.len > 65_536 {
		return error('sandbox: cell source exceeds 64 KiB limit')
	}
	src_lower := source.to_lower()
	for pat in forbidden_param_patterns {
		if src_lower.contains(pat) {
			return error('sandbox: cell source contains disallowed token `${pat}`')
		}
	}
	for key, val in params {
		if key.len > 128 || val.len > 131_072 {
			return error('sandbox: parameter `${key}` exceeds size bounds')
		}
		v_lower := val.to_lower()
		for pat in forbidden_param_patterns {
			if v_lower.contains(pat) {
				return error('sandbox: parameter `${key}` contains disallowed token `${pat}`')
			}
		}
	}
}

const sensitive_param_tokens = [
	'api_key',
	'apikey',
	'secret',
	'token',
	'password',
	'passwd',
	'authorization',
	'private_key',
	'credential',
]

// wrap_sensitive_value wraps a sensitive string in V stdlib `x.secret.Secret` so formatting and JSON encoding redact it.
pub fn wrap_sensitive_value(value string) secret.Secret {
	return secret.new(value)
}

// is_sensitive_param_key reports whether `key` names a credential or secret parameter that should be redacted in logs or exports.
pub fn is_sensitive_param_key(key string) bool {
	lower := key.trim_space().to_lower()
	for tok in sensitive_param_tokens {
		if lower.contains(tok) {
			return true
		}
	}
	return false
}

// redact_sensitive_params returns a copy of `params` where sensitive values are replaced via `x.secret` redaction.
pub fn redact_sensitive_params(params map[string]string) map[string]string {
	mut out := map[string]string{}
	for k, v in params {
		if is_sensitive_param_key(k) {
			out[k] = secret.new(v).str()
		} else {
			out[k] = v
		}
	}
	return out
}
