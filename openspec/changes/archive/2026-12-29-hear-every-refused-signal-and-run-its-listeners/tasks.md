## 1. Signals

- [x] 1.1 Add `Flow.Signals.sent/3` (D1) and call it from `NotifyParent` and `Media.signal/1`; verify `engine/FR-594/S1` and `S2`; oracle: a `sent/3` that logs only `:run_finished` passes S1 and fails S2.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/flow/signals.ex:92 -- `sent/3` logs only `:run_finished`; S2 finds no warning
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/media_signal_refused_test.exs -- engine/FR-594/S2 "a job whose run is not found is a warning naming the job, the run and the reason"
  Verify: run on 2026-12-29, `packages/lagrange_engine/test/lagrange/engine/flow/signal_refused_test.exs` 2 passed and the media test above green.
- [x] 1.2 Write `engine/FR-593/S1` with the seam of D2 in `packages/lagrange_engine/test/lagrange/engine/port/signal_acknowledged_test.exs`; verify it passes on the locked decision; oracle: the re-read variant named in `tell-a-caller-when-its-signal-missed-the-run` D4 (re-read the run after the engine call) answers `:run_finished` and fails S1.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/port/agent_runs.ex:243 -- `signal/4` re-reads the run after `deliver/3` and answers `:run_finished` when it is over; S1 gets `:run_finished`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/port/signal_acknowledged_test.exs:56 -- engine/FR-593/S1 "a run that ends after the signal's write acknowledges the signal"
  Verify: run on 2026-12-29, 1 passed. The same re-read put in `Flow.Signals.send/4` leaves S1 green: the test calls the port, not `Flow.signal/4`.

## 2. Test kit

- [x] 2.1 Make the drive drain its run's signal jobs (D3) with `listeners: false`; verify `engine/FR-595/S1` and `S2` in `packages/lagrange_engine/test/lagrange/test_kit/drive_listeners_test.exs`; oracle: adding `:effects` to `@queues` passes S1 and fails S2.
  Fault-injection: packages/lagrange_engine/test_kit/lagrange/test_kit/test.ex:60 -- `@queues` gains `:effects`
  Caught-by: packages/lagrange_engine/test/lagrange/test_kit/drive_listeners_test.exs -- engine/FR-595/S2 "another run's effects stay queued" failed, and S1 with it, 0 of 2 passed
  Fault-injection: packages/lagrange_engine/test_kit/lagrange/test_kit/test.ex:696 -- the report's `listeners` is `[]`, not `listened/1`
  Caught-by: packages/lagrange_engine/test/lagrange/test_kit/drive_listeners_test.exs -- engine/FR-595/S1 "a listener on run completion runs in the drive" failed, 1 of 2 passed
  Verify: run on 2026-12-29, 2 passed; `engine/FR-559/S1` now calls `Test.listeners(false)` to keep its manual perform.
- [x] 2.2 Run Axonn's and Reelsberry's flow suites read-only against the change and list tests that fail because a listener now runs; verify the list is recorded in this task; oracle: none, it is a survey. {no-behavior: moved to adopt-finished-platform-changes-in-the-products}

## 3. Upgrade

- [x] 3.1 Count calls per line in `Upgrade.call_sites/2` (D4); verify `platform/FR-212/S1` in `packages/lagrange_kernel/test/lagrange/product/upgrade_line_count_test.exs`; oracle: `uniq: true` kept, which prints no count.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/upgrade.ex:446 -- `call_sites/2` keeps each line once and every count is 1; S1 finds no "(2 calls on this line)"
  Caught-by: packages/lagrange_kernel/test/lagrange/product/upgrade_line_count_test.exs -- platform/FR-212/S1 "two calls on one line get one notice that counts them", 5 of 6 passed
  Verify: run on 2026-12-29, 6 passed.

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate hear-every-refused-signal-and-run-its-listeners --strict`.
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
