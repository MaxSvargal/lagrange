## 1. Deployment row

- [x] 1.1a Add nullable `waiting_since` (`:utc_datetime_usec`) and `wait_detail` (`:string`) and a `wait_for_room` update action setting both to `packages/lagrange_hosting/lib/lagrange/hosting/deployment.ex`; the build clears both when its wait ends; oracle: `sandbox/FR-324/S2` in `test/lagrange/hosting/publish/wait_for_room_test.exs`
- [ ] 1.1 Add `:queued` to `@terminal_states` and the `advance` transition from `:building` to `:queued`, and clear the wait fields in `advance`; oracle: a unit test transitions `:building` → `:queued` and `advance` clears the fields. With 2.2.
- [x] 1.2 Add the two columns to `packages/lagrange_hosting/test/support/migrations`; oracle: the package suite migrates and passes

## 2. Wait for room in the build

- [x] 2.1 In `Phases.started_sandbox/2`, on a no-capacity refusal or a start waiting in `AwaitCapacity`, recheck with a backoff from 500 ms to 10 s up to `Placements.admission_wait_ms/0`, mark the row through `wait_for_room` on the first wait, and clear it when the wait ends; `Phases.build/1` passes its deployment; no `Publish.Room` module was needed; oracle: `test/lagrange/hosting/publish/wait_for_room_test.exs` `sandbox/FR-324/S1` and S2
- [ ] 2.2 Return `{:no_room, detail}` from the build when the wait runs out, and end it `:queued` in `Steps.failed/4` and `Steps.interrupted/2` (row building with `waiting_since` set) before the `@ending` clause; oracle: `test/lagrange/hosting/workers/resume_queued_deployment_test.exs` `sandbox/FR-326/S1` and S4 {tier: standard}

## 3. Make room

- [x] 3.1 Add `Lagrange.Hosting.Beam.Eviction.make_room/3`: running on-demand sandboxes of any owner idle for `:evict_idle_ms` (10 minutes; both `last_request_at` and `state_changed_at` older), never visited first and then least recently visited, stopped one at a time with `Lifecycle.stop_sandbox(record, reason: :evicted, operation_detail: "evicted: freed ...")` until the reservation fits, nothing while `IdleSandboxSweepWorker.activity_signal/0` is stale, never the sandbox being placed; `Placements.reserve` calls it on `:no_capacity` and retries once, and `AwaitCapacity` calls `Placements.make_room/1` before it snoozes; oracle: `test/lagrange/hosting/beam/pressure_eviction_test.exs` `sandbox/FR-325/S1` and S2, and the sweep's existing tests still pass

## 4. Resume queued deploys

- [ ] 4.1 Add `Lagrange.Hosting.Workers.ResumeQueuedDeployment` (unique per `environment_id`, args from `Steps.snapshot/1`), inserted when a row ends `:queued`; it makes room, snoozes `Placements.recheck_in(30)` while there is none, inserts `DeploymentWorker.job/5` for the same commit once there is, and ends when a newer deployment of the environment exists; oracle: `sandbox/FR-326/S2` and S3

## 5. Reap stale starts

- [ ] 5.1 In `StrandedSandboxes.evaluate/1`, before counting, fail records `:starting` past `ApplicationLiveness.hold_ms/0` on a placed mechanism with no active placement and not in `Placements.waiting_ids/0`, through `mark_failed(:timeout, detail)`; oracle: `test/lagrange/hosting/stranded_sandboxes_test.exs` `sandbox/FR-327/S1` and S2 {tier: standard}

## 6. Measured memory

- [ ] 6.1 Add `reserved_mb`, `total_mb`, `measured_bytes` and `measured_at` to each gateway measure in `Capacity.view/1`; oracle: `test/lagrange/hosting/beam/capacity_measured_test.exs` `sandbox/FR-328/S1` and S2 {tier: standard}

## 7. Gates

- [ ] 7.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0
