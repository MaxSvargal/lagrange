Approved by the operator on 2026-11-25 ("apply all the optimizations", answering the tests-research-1126 findings).

## 1. The setting

- [x] 1.1 Write a `long_pole:` case first in `packages/gatehouse/test/gatehouse/tests/settings_test.exs` (unset reads 0.5, `0` reads 0.0, a negative or non-number is refused with the key named); red with no key. Then add `long_pole:` to `Gatehouse.Tests.Settings` beside `merge_floor:` (design D4). Verify `mix test test/gatehouse/tests/settings_test.exs` in packages/gatehouse. Oracle: a default of 0 passes the `0` case and fails the unset case. {tokens: 15000}
  Verified: 2026-11-25, red with no key, settings_test.exs passes.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/settings.ex -- the `long_pole:` default is 0
  Caught-by: packages/gatehouse/test/gatehouse/tests/settings_test.exs -- "long_pole: is a share, one half when unset, 0 off, and changes no test's key"

## 2. The order (`testing/FR-1360`)

- [x] 2.1 After 1.1, write `testing/FR-1360/S1` to `S4` first in `packages/gatehouse/test/gatehouse/tests/long_pole_order_test.exs` (`async: true`) with the fake table and recorded-durations project of `step_queue_test.exs`; S1 and S4 are red on the base, where rank orders first. Then put the pole key in front of the sort in `Gatehouse.Tests.Lanes.affected_lanes/4` (design D1, D2). Verify S1 to S4, `step_queue_test.exs`, `risk_order_test.exs`, `small_item_merge_test.exs` and `item_floor_test.exs`. Oracle: a share read against the predicted total instead of the predicted wall moves nothing in S1; ignoring rank 0 fails S2. {tokens: 40000}
  Verified: 2026-11-25, S1, S2 and S4 red on the base, S1 to S4, step_queue, risk_order, small_item_merge, item_floor and machine_global_cut pass. The times of risk_order's FR-1073/S3 went from 30, 50 and 90 s to 40, 50 and 60 s, its assertion unchanged: at 90 s of 170 the far file is a long pole. The oracle's total is caught by S4, not S1: half of S1's 550 s total is still under its 400 s item.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `pole?/3` reads the share against twice the predicted wall
  Caught-by: packages/gatehouse/test/gatehouse/tests/long_pole_order_test.exs -- "several long poles go longest first"
- [x] 2.2 After 2.1, write `testing/FR-1360/S5` first in the same file, capturing the start line through `Mix.Shell.Process`; red while the line names no pole. Then add the `long poles:` part to the start line and honour `long_pole: 0`. Verify S5 and the tests of 2.1. Oracle: a line printed from the items before the sort names an item that was not moved. {tokens: 20000}
  Verified: 2026-11-25, S5 red while the line named no pole; S5 and the tests of 2.1 pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `moved_ahead/4` names every long pole, moved or not
  Caught-by: packages/gatehouse/test/gatehouse/tests/long_pole_order_test.exs -- "the start line names no pole that keeps its place"

- [x] 2.3 After 2.2, write `testing/FR-1360/S6` first in `packages/gatehouse/test/gatehouse/tests/long_pole_order_test.exs` with two steps on one `with_slot` pool; red while a slot goes to the step that asked first. Then let the pool pick the longest waiting item across steps. Verify S6 and the tests of 2.1. Oracle: a pool ordered by request time starts the 1400 s item last. {tokens: 30000}
  Verified: 2026-11-26, S6 red while both slots went to the step that asked first; S6, the tests of 2.1, and the admission, prediction, only_tags, lanes, lanes_alone and lane env tests pass. lanes_stop_queue S1 times out on some runs under load 70 on the base too; its wait averages 3.2 s here and 3.7 s on the base against its 5 s.
  As built: each step keeps its own order and the rule picks among the steps' next items; a lane with no prediction (a tier lane, a lane the table renamed) goes after the long poles.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `next/1` takes the first head, in request order
  Caught-by: packages/gatehouse/test/gatehouse/tests/long_pole_order_test.exs -- "two steps on one slot pool start the longer item first"

## 3. Measure

- [x] 3.1 {no-behavior: measurement} After 2.2 reaches the dev1 seat, read two full `affected` steps before (`prepush-7ae68a9f`, `prepush-939c62e1`) and two after: the start offset of the three longest items from the progress ticks, the step's wall time and the most items at once. Record them with `MEASURED <date>` in `docs/agents/measurements.md`. Verify the rows are there and compare with proposal.md, Metric. {tokens: 15000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate start-the-long-poles-first --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.