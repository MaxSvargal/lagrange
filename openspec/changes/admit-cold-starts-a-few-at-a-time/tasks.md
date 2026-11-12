## 1. The gate

- [x] 1.1 Add `Lagrange.Hosting.Config.start_gate/0` and `Lagrange.Hosting.StartGate`, started among the extension's children, with the `LAGRANGE_SANDBOX_START_LIMIT` and `LAGRANGE_SANDBOX_START_MEMORY_FLOOR_MB` rows; verify `sandbox/FR-313/S1`–`S4` in `packages/lagrange_hosting/test/lagrange/hosting/start_gate_test.exs`; oracle: with waiters kept in arrival order S2 fails.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/start_gate.ex -- `Enum.sort_by([waiter | state.waiting], & &1.rank)` became `state.waiting ++ [waiter]`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/start_gate_test.exs -- "a visitor's start runs before a boot recovery's, and an application start before a sandbox start"
- [x] 1.2 Run `ColdStartWorker`, `AwaitCapacity`, `RestartSandbox`, `StartApplication` and `RestartApplication` starts through `StartGate.run/3` at their job's priority; verify `sandbox/FR-313/S3` for a cold start in `packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs` and the package's worker tests passing unchanged.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/workers/cold_start_worker.ex -- `else: StartGate.run(job.priority, :sandbox, fn -> start(environment_id, args, job) end)` became `else: start(environment_id, args, job)`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs -- "a visitor's start on a node with every slot taken snoozes and leaves the record"

## 2. Retry a host-cause failure

- [x] 2.1 `ColdStartWorker` takes five attempts and moves a request-driven start that failed by a host cause back to `starting` and errors; verify `sandbox/FR-313/S5` in `packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs`; oracle: on main the first attempt answers `:ok` and the record reads `failed`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/workers/cold_start_worker.ex -- the `job.attempt < job.max_attempts ->` clause became `false ->`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs -- "a visitor's start that fails for the host stays starting and retries"
