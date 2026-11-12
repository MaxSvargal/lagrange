## 1. The gate

- [x] 1.1 Add `Lagrange.Hosting.StartGate`, started among the extension's children and reading its `limit:` and `memory_floor_mb:` settings itself, with the `LAGRANGE_SANDBOX_START_LIMIT` and `LAGRANGE_SANDBOX_START_MEMORY_FLOOR_MB` rows; verify `sandbox/FR-313/S1`–`S4` in `packages/lagrange_hosting/test/lagrange/hosting/start_gate_test.exs`; oracle: with waiters kept in arrival order S2 fails.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/start_gate.ex -- `{promoted, @kinds[waiter.kind], waiter.seq}` became `{waiter.seq}`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/start_gate_test.exs -- "a visitor's start runs before a boot recovery's, and an application start before a sandbox start"
- [x] 1.2 Run `ColdStartWorker`, `AwaitCapacity`, `RestartSandbox`, `StartApplication` and `RestartApplication` starts through `StartGate.run/3` with their job; verify `sandbox/FR-313/S3` for a cold start in `packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs` and the package's worker tests passing unchanged.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/workers/cold_start_worker.ex -- `else: StartGate.run(job, :sandbox, fn -> start(environment_id, args, job) end)` became `else: start(environment_id, args, job)`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs -- "a visitor's start on a node with every slot taken snoozes and leaves the record"
- [x] 1.3 Lower a waiter's priority number by one per minute since its job was queued, so a boot recovery is not starved by steady visitor load; verify `sandbox/FR-313/S2` in `packages/lagrange_hosting/test/lagrange/hosting/start_gate_test.exs`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/start_gate.ex -- `max(waiter.priority - div(age_ms(waiter.since, now), @promote_ms), 0)` became `waiter.priority`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/start_gate_test.exs -- "a boot recovery's start queued minutes ago runs before a visitor's queued now"
- [x] 1.4 Grant a free slot when a waiter's wait expires, so a slot freed while memory was short is not left idle; verify `sandbox/FR-313/S3` in `packages/lagrange_hosting/test/lagrange/hosting/start_gate_test.exs`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/start_gate.ex -- `state = grant(state)` in the `{:expire, ref}` clause was removed
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/start_gate_test.exs -- "a slot freed while memory was short goes to a waiter once memory returns"
- [x] 1.5 Start a job queued 5 minutes ago or more through the memory floor, emitting `floor_passed` and logging it; verify `sandbox/FR-313/S4` in `packages/lagrange_hosting/test/lagrange/hosting/start_gate_test.exs` and `packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/start_gate.ex -- `age_ms(since, now) >= @floor_pass_ms` became `false`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/start_gate_test.exs -- "a start queued 5 minutes ago starts through the memory floor"
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs -- "a visitor's start held back by the memory floor starts once queued 5 minutes"
- [x] 1.6 Let a start inside a held one, in its process or one it spawned (`$callers`), run in that slot.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/start_gate.ex -- `callers = Lagrange.Owner.chain()` became `callers = [self()]`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/start_gate_test.exs -- "a start inside a held one, in a process it spawned, runs in that slot"

## 2. Retry a host-cause failure

- [x] 2.1 `ColdStartWorker` gives a visitor's request five attempts and an owed relaunch twenty, and moves a start that failed by a host cause with attempts left back to `starting` through `:retry_start`, clearing the failure, and errors; verify `sandbox/FR-313/S5` in `packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs`; oracle: on main the first attempt answers `:ok` and the record reads `failed`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/workers/cold_start_worker.ex -- the `job.attempt < job.max_attempts ->` clause became `false ->`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs -- "a visitor's start that fails for the host stays starting and retries"
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/workers/cold_start_worker.ex -- `action: :retry_start` became `action: :mark_starting`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs -- "a visitor's start that fails for the host stays starting and retries"
- [x] 2.2 Only a visitor's request (`visitor: true`) or an owed relaunch takes more than one attempt; a warm start or availability check fails once; verify in `packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/workers/cold_start_worker.ex -- `true -> 1` became `true -> @visitor_attempts`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs -- "a warm start that fails for the host is not retried"
- [x] 2.3 Key the job's uniqueness on `owed` and `visitor` too, so an owed relaunch beside a visitor's start keeps its twenty attempts; verify in `packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs`.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/workers/cold_start_worker.ex -- `keys: [:environment_id, :owed, :visitor]` became `keys: [:environment_id]`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_retry_test.exs -- "an owed relaunch beside a visitor's start keeps its own attempts"
