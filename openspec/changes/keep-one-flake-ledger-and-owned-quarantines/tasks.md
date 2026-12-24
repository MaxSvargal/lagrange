## 1. The flake ledger

- [x] 1.1 Write `testing/FR-1083/S1` first in `packages/gatehouse/test/gatehouse/tests/flake_events_test.exs` over a fixture app whose test reads a flag file the test writes; red on `main`, where no flake is recorded. Then add the test key of design D1 and the `recorder` writer of D2 to `Gatehouse.Tests.Recorder`. Verify S1 and the existing recorder tests. Oracle: a flip check by file path instead of closure key writes a flake after the dependency change and fails S1's second half; a writer that changes the exit status fails its first.
  Verify: `testing/FR-1083/S1` passes over a fixture app run twice under `mix test` with the recorder; red before the writer (no `flake` event); `durations_test.exs`, `quarantine_test.exs` and `affected_test.exs` pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/recorder.ex -- finish/1 chose flipped files by a recorded duration for the file path instead of the closure key's pass
  Caught-by: packages/gatehouse/test/gatehouse/tests/flake_events_test.exs:87 -- "a flip under one key"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/flake.ex -- record/3 ended with System.halt(0), so the failing run exited 0
  Caught-by: packages/gatehouse/test/gatehouse/tests/flake_events_test.exs:87 -- "a flip under one key"
- [x] 1.2 Write `testing/FR-1083/S2` first in `packages/gatehouse/test/gatehouse/tests/repeat_test.exs`; red on `main`. Then make `Gatehouse.Tests.Repeat` append the `seed_repeat` event before it raises. Verify S2 and the existing repeat tests. Oracle: a writer placed after the raise never runs and fails S2.
  Verify: `testing/FR-1083/S2` passes with a stand-in `mix` failing two of four seeded runs; red before the writer (the step raised, no `flake` event); the other `repeat_test.exs` tests and `repeat_pool_test.exs` pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/repeat.ex -- packages/4 wrote the seed_repeat events after Mix.raise in the failing branch
  Caught-by: packages/gatehouse/test/gatehouse/tests/repeat_test.exs:85 -- "the seed-repeat"
- [x] 1.3 Write `testing/FR-1083/S3` first in `packages/gatehouse/test/gatehouse/step_flake_test.exs`; red on `main`. Then add `step_flake` to `Gatehouse.Gates` by design D2, reading the previous `gate_run` event of the same gate and tree. Verify S3 and the existing `gates_test.exs`. Oracle: a writer that compares only the gate and step, not the tree hash, writes a `step_flake` in S3's second half, where a tracked file changed, and fails it.
  Verify: `testing/FR-1083/S3` passes over fixture repositories; red before the writer (no `step_flake` event); `gates_test.exs`, `events_test.exs`, `catches_test.exs`, `gates_outcome_test.exs` and `events_hygiene_test.exs` pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/catches.ex -- previous/3 matched every gate_step line of the gate and step, ignoring the tree hash
  Caught-by: packages/gatehouse/test/gatehouse/step_flake_test.exs:27 -- "a step flake needs the same tree"
- [x] 1.4 Write `testing/FR-1083/S4` first in `packages/gatehouse/test/gatehouse/tests/flake_events_test.exs`; red on the base, where the key keeps the app name with its space and no event is written. Then hash the app name in `Gatehouse.Tests.Flake.key/3` when the key still does not fit, and resolve `~` app names in `Gatehouse.Tests.FlakeRate`. Oracle: a key that cuts to 80 bytes instead of hashing fits, but merges two tests sharing an 80-byte prefix and prints the wrong name; a fixture with two such tests fails it. (SCR-001)
  Verify: `testing/FR-1083/S4` passes over a fixture app named `flaky app` whose test file's plain key is over 80 bytes, holding a steady test and a flipping one: the recorder writes one `recorder` flake keyed `~<hash>/~<hash>:<hash>`, and `mix gatehouse.flake.rate` prints "b flips"; red before the change (no `flake` event: the hashed-path key kept the space). The other `test/gatehouse/tests/` suites pass (93 tests).
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/flake.ex -- key/3 cut the plain key to 80 bytes with whitespace replaced instead of hashing the app name, so the key lost its name hash
  Caught-by: packages/gatehouse/test/gatehouse/tests/flake_events_test.exs:128 -- "a long key keeps its event"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/flake.ex -- app?/2 hashed the whole app directory path instead of its name, so a `~` app named no directory
  Caught-by: packages/gatehouse/test/gatehouse/tests/flake_events_test.exs:128 -- "a long key keeps its event"
- [ ] 1.5 When `name-the-load-flakes-and-fix-them-at-their-causes` task 1.1 is on the base, write `testing/FR-1083/S5` first in `packages/gatehouse/test/mix/tasks/gatehouse_flake_test.exs`, over that task's fixture; red on the base, where the harness writes no event. Then make `mix gatehouse.flake` call `Gatehouse.Tests.Flake.record/3` with source `load` once per failing test after its last run. Oracle: a writer called per failing run writes two events for a test that fails twice and fails S5; a writer that runs only when every run fails writes none for S5's fixture and fails it. (SCR-002) {tier: standard}
  Blocked: `mix gatehouse.flake` (`name-the-load-flakes-and-fix-them-at-their-causes` task 1.1) is not on the base.

## 2. Owned quarantines

- [x] 2.1 Write `testing/FR-1084/S1` first in `packages/gatehouse/test/gatehouse/tests/quarantine_test.exs`; red on `main`. Then extend `Gatehouse.Tests.Quarantine.check/2` by design D3. Verify S1 and the existing quarantine tests. Oracle: refusing a tag with no flake event fails the second tag's pass; recording on every run gives two events and fails S1.
  Verify: `testing/FR-1084/S1` passes over a fixture checkout whose suite is an app; red before the change (`{:ok, []}`, no refusal, no event); the eight existing `quarantine_test.exs` tests pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/quarantine.ex -- the archived-owner clause also refused owner "max", the tag with no flake event
  Caught-by: packages/gatehouse/test/gatehouse/tests/quarantine_test.exs:250 -- "an archived owner is refused, a new tag is recorded once and warned on"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/quarantine_ledger.ex -- record/4 appended a quarantined event on every run, ignoring the recorded set
  Caught-by: packages/gatehouse/test/gatehouse/tests/quarantine_test.exs:250 -- "an archived owner is refused, a new tag is recorded once and warned on"
- [x] 2.2 Write `testing/FR-1084/S2` first in the same file; red on `main`. Then make `Quarantine.report/2` append `quarantine_run` and `mix gatehouse.quarantine` print the list of design D3. Verify S2. Oracle: counting passes since the tag instead of since the last failure names a test with a failure at run 8 releasable and fails the 9-pass half.
  Verify: `testing/FR-1084/S2` passes: the report-only lane runs a fixture app's two quarantined tests over seeded `quarantine_run` events, names the one with 10 passes after its failure releasable and not the one with 9, and appends one run event per test; red before the change (the old line has no expiry or passes); the other `quarantine_test.exs` tests pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/quarantine_ledger.ex -- stats/2 counted every passed run since the tag instead of those after the last failure
  Caught-by: packages/gatehouse/test/gatehouse/tests/quarantine_test.exs:286 -- "releasable after 10 passing runs since the last failure, not 9"

## 3. Rate and register

- [x] 3.1 Write `testing/FR-1085/S1` first in `packages/gatehouse/test/gatehouse/tests/flake_rate_test.exs`; red on `main`. Then add the `-runs` counter to the recorder, `mix gatehouse.flake.rate` and the `tests: [flake:]` settings with the defaults of design D7 by design D4 and D6. Verify S1. Oracle: a rate that ignores the window counts `b`'s 40-day-old flake, reaches 2 events, marks `b` flaky and fails S1.
  Verify: `testing/FR-1085/S1` passes over a fixture checkout: with 2 flakes of `a` over 40 runs, and 1 of `b` over 500 runs plus one 40 days old, `mix gatehouse.flake.rate` prints `a` with its name and returns it alone; red before the change (no `FlakeRate`); the recorder test counts two runs each for a passed and a failed test and none for a skipped one; the quarantine, flake-event, durations and settings tests pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/flake_rate.ex -- flaky/3 counted flake events of any date, ignoring the window
  Caught-by: packages/gatehouse/test/gatehouse/tests/flake_rate_test.exs:32 -- "threshold and window: a is flaky, b is not"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/flake_rate.ex -- record_runs/3 wrote this run's count over the week's count instead of adding to it
  Caught-by: packages/gatehouse/test/gatehouse/tests/flake_rate_test.exs:55 -- "the recorder counts each test that ran, once per run, in its week"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/flake.ex -- file/2 hashed the basename instead of the path relative to the app, so a `~` key named no file
  Caught-by: packages/gatehouse/test/gatehouse/tests/flake_rate_test.exs:83 -- "a key whose path is hashed still prints its test's name"
- [ ] 3.2 When `keep-main-clean-at-each-landing` is on the base, write `testing/FR-1085/S2` first in the same file, then add the `flake` lines to the `warnings` step and `--register`. Oracle: a row keyed by test name instead of the test key does not match and fails the second step run. {tier: standard}
  Blocked: `keep-main-clean-at-each-landing` is not on the base (neither under `openspec/changes/` nor in its archive), and the task starts when it is. `testing/FR-1085/S2` stays unwritten until then; `mix gatehouse.flake.rate` of 3.1 already gives the flaky list the step will read.
- [ ] 3.3 When `land-every-lane-through-one-queue` is on the base, write `testing/FR-1085/S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_test.exs`, then add design D5 and D8 to the landing run. Oracle: a check that accepts any flake event, including one after the lane's first commit, lands the second lane and fails S3. {tier: standard}
  Blocked: `land-every-lane-through-one-queue` is not on the base: `packages/gatehouse_openspec` has no landing queue or `land_queue_test.exs`, so the landing run of design D5 and D8 has no place to go yet.

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate keep-one-flake-ledger-and-owned-quarantines --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
  Verify: `mix precommit` exits 0 (last row `dead_paths ok`), `mix gatehouse.openspec.ids` prints `id collisions: 0`, and `openspec validate keep-one-flake-ledger-and-owned-quarantines --strict` prints `Change 'keep-one-flake-ledger-and-owned-quarantines' is valid`.
