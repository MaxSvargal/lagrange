## 1. Deployment row

- [ ] 1.1 Add `:queued` to `@terminal_states` and the `advance` transition from `:building` to `:queued` in `packages/lagrange_hosting/lib/lagrange/hosting/deployment.ex`; add nullable `waiting_since` (`:utc_datetime_usec`) and `wait_detail` (`:string`), a `wait_for_room` update action setting both, and clear both in `advance`; oracle: a unit test transitions `:building` → `:queued` and `advance` clears the fields
- [ ] 1.2 Add the two columns to `packages/lagrange_hosting/test/support/migrations`; oracle: the package suite migrates and passes

## 2. Wait for room in the build

- [ ] 2.1 Expose `Placements.reservation_for/1` over `reservation_mb/2` and add `Lagrange.Hosting.Publish.Room` (recheck `room_for?/1` with the `reserve_local` backoff up to `:admission_wait_ms`, mark the row through `wait_for_room`, retry `started_sandbox/1`); call it from `Phases.build/1` on a no-capacity refusal or a waiting start; oracle: `test/lagrange/hosting/publish/wait_for_room_test.exs` `sandbox/FR-324/S1` and S2
- [ ] 2.2 Return `{:no_room, detail}` from the build when the wait runs out, and end it `:queued` in `Steps.failed/4` and `Steps.interrupted/2` (row building with `waiting_since` set) before the `@ending` clause; oracle: `test/lagrange/hosting/workers/resume_queued_deployment_test.exs` `sandbox/FR-326/S1` and S4

## 3. Make room

- [ ] 3.1 Generalize `IdleSandboxSweepWorker.idle_sandbox_ids/0` to take an owner and a window (both `last_request_at` and `state_changed_at` older), make `signal_fresh?/0` public, add `:make_room_idle_ms` (default 10 minutes) to the `Placements` config, and stop the longest idle one per recheck from `Room` with `Lifecycle.stop_sandbox(id, reason: :idle)`, appending it to `wait_detail`; oracle: `test/lagrange/hosting/publish/make_room_test.exs` `sandbox/FR-325/S1` and S2, and the sweep's existing tests still pass

## 4. Resume queued deploys

- [ ] 4.1 Add `Lagrange.Hosting.Workers.ResumeQueuedDeployment` (unique per `environment_id`, args from `Steps.snapshot/1`), inserted when a row ends `:queued`; it makes room, snoozes `Placements.recheck_in(30)` while there is none, inserts `DeploymentWorker.job/5` for the same commit once there is, and ends when a newer deployment of the environment exists; oracle: `sandbox/FR-326/S2` and S3

## 5. Reap stale starts

- [ ] 5.1 In `StrandedSandboxes.evaluate/1`, before counting, fail records `:starting` past `ApplicationLiveness.hold_ms/0` on a placed mechanism with no active placement and not in `Placements.waiting_ids/0`, through `mark_failed(:timeout, detail)`; oracle: `test/lagrange/hosting/stranded_sandboxes_test.exs` `sandbox/FR-327/S1` and S2

## 6. Measured memory

- [ ] 6.1 Add `reserved_mb`, `total_mb`, `measured_bytes` and `measured_at` to each gateway measure in `Capacity.view/1`; oracle: `test/lagrange/hosting/beam/capacity_measured_test.exs` `sandbox/FR-328/S1` and S2

## 7. Gates

- [ ] 7.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0
