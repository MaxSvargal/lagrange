## 1. The flake ledger

- [ ] 1.1 Write `testing/FR-1083/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/flake_events_test.exs` over a fixture app whose test reads a flag file the test writes; red on `main`, where no flake is recorded. Then add the test key of design D1 and the `recorder` writer of D2 to `Gatehouse.Tests.Recorder`. Verify S1, S2 and the existing recorder tests. Oracle: a flip check by file path instead of closure key writes a flake in S2 and fails it; a writer that changes the exit status fails S1.
- [ ] 1.2 Write `testing/FR-1083/S3` first in `packages/gatehouse/test/gatehouse/tests/repeat_test.exs`; red on `main`. Then make `Gatehouse.Tests.Repeat` append the `seed_repeat` event before it raises. Verify S3 and the existing repeat tests. Oracle: a writer placed after the raise never runs and fails S3.
- [ ] 1.3 Write `testing/FR-1083/S4` first in `packages/gatehouse/test/gatehouse/step_flake_test.exs`; red on `main`. Then add `step_flake` to `Gatehouse.Gates` by design D2, reading the previous `gate_run` event of the same gate and tree. Verify S4 and the existing `gates_test.exs`. Oracle: a writer that compares only the gate and step, not the tree hash, writes a `step_flake` in S4's second half, where a tracked file changed, and fails it.

## 2. Owned quarantines

- [ ] 2.1 Write `testing/FR-1084/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/quarantine_test.exs`; red on `main`. Then extend `Gatehouse.Tests.Quarantine.check/2` by design D3. Verify S1, S2 and the existing quarantine tests. Oracle: refusing a tag with no flake event passes S2's event count and fails its pass; recording on every run gives two events and fails S2.
- [ ] 2.2 Write `testing/FR-1084/S3` first in the same file; red on `main`. Then make `Quarantine.report/2` append `quarantine_run` and `mix gatehouse.quarantine` print the list of design D3. Verify S3. Oracle: counting passes since the tag instead of since the last failure names a test with a failure at run 8 releasable and fails the 9-pass half.

## 3. Rate and register

- [ ] 3.1 Write `testing/FR-1085/S1` first in `packages/gatehouse/test/gatehouse/tests/flake_rate_test.exs`; red on `main`. Then add the `-runs` counter to the recorder and `mix gatehouse.flake.rate` by design D4 and the `tests: [flake:]` settings. Verify S1. Oracle: a rate that ignores the window counts `b`'s 40-day-old flake, reaches 2 events, marks `b` flaky and fails S1.
- [ ] 3.2 When `keep-main-clean-at-each-landing` is on the base, write `testing/FR-1085/S2` first in the same file, then add the `flake` lines to the `warnings` step and `--register`. Oracle: a row keyed by test name instead of the test key does not match and fails the second step run.
- [ ] 3.3 When `land-every-lane-through-one-queue` is on the base, write `testing/FR-1085/S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_test.exs`, then add design D5 to the landing run. Oracle: a check that accepts any flake event, including one after the lane's first commit, lands the second lane and fails S3.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate keep-one-flake-ledger-and-owned-quarantines --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
