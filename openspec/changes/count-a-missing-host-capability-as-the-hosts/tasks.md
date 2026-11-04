## 1. File a refused host capability as the host's

- [x] 1.1 Classify `capability_unavailable` and `:no_capacity` as `:mechanism_error` with the refusal as detail; verify `sandbox/FR-302/S1`; oracle: a capability refusal and a memory-cap failure recorded through `mark_failed`, then `host_failures/1` and `relaunch_report(false)` over the mechanism double.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/provision.ex -- `capability_unavailable: :mechanism_error` became `capability_unavailable: :resource_cap`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_host_failures_test.exs -- "a start refused for a host capability is relaunched, one over its own cap is not"
- [x] 1.2 Refile the records an older release misfiled, from `BootRecovery.run/1`; verify `sandbox/FR-302/S2`; oracle: a misfiled record and a memory-cap record, then `BootRecovery.run/0`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/workers/cold_start_worker.ex -- the filter dropped `contains(failure_detail, "capability_unavailable")`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_host_failures_test.exs -- "boot recovery refiles a capability refusal recorded as the tenant's cap"
  Result: skipping the call in `BootRecovery.run/1` and passing `detail: nil` each failed the same test.
- [x] 1.3 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0.
