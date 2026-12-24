## 1. The target

- [x] 1.1 Write `coding-loop/FR-561/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_target_test.exs` with a fake load reader; S2 is red on the base, where no target exists and the watch starts up to `lanes` over the bound. Then add `lanes_min` to `Lagrange.Loop.HostProfile` and the target of design D1 and D2 to `Lagrange.Loop.Watch`. Oracle: a watch that drops straight to `lanes_min` passes S2's floor but not its one-per-tick record; a watch that stops a loop to meet the target fails S2's running count.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_target_test.exs test/host_profile_test.exs test/lagrange/loop/load_admission_test.exs` green, S2 red on the base.
  Fault-injection: not run (operator mode; checks run once by the orchestrator). Caught-by: S2 records the targets [6, 5, 5] over load, so a drop straight to `lanes_min` fails it.

## 2. The share

- [x] 2.1 After 1.1, write `coding-loop/FR-562/S1` in `packages/lagrange_loop/test/lagrange/loop/loop_metrics_test.exs`, then record the tick's idle lanes by cause (design D3) and add the share and causes to `metrics` and `status`; time the share query on 30000 tick rows and record it `MEASURED <date>` in `docs/agents/measurements.md`. Oracle: counting one idle minute under two causes makes S1's causes sum to more than the 60 idle slot-minutes.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/loop_metrics_test.exs test/lagrange/loop/status_metrics_test.exs` green.
  Fault-injection: not run (operator mode). Caught-by: S1 asserts the causes sum to the 60 idle slot-minutes. The 30000-row timing is not measured yet (operator mode forbids runs on the loaded machine); the design's budget of under 1 s stands until it is.

## 3. Refill and the item

- [x] 3.1 After 2.1, write `coding-loop/FR-563/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_refill_test.exs` with `Lagrange.Loop.Test.StewardCase` and `Lagrange.Loop.Test.StewardFake`. Then add the `seat_below_target` row and its steward trigger (design D4). Oracle: a trigger written at once instead of after `refill_after` answers the ask in S2.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_refill_test.exs test/lagrange/loop/steward_policy_test.exs test/lagrange/loop/steward_shadow_test.exs` green.
  Fault-injection: not run (operator mode). Caught-by: S2 asserts no row and no act at 5 minutes, so a row written at once fails it. Rows go to the verdict stream through the watch's `:verdicts` option; policy entries match them by `trigger: [row: "seat_below_target", cause: ...]`.
- [x] 3.2 After 3.1, write `coding-loop/FR-564/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/seat_item_test.exs`, then add the seat item of design D5. Oracle: an item per tick leaves two items in S1; an item keyed by cause leaves a second one when the cause moves.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/seat_item_test.exs test/lagrange/loop/idle_test.exs` green.
  Fault-injection: not run (operator mode). Caught-by: S1 calls the tick's item step twice and finds one item keyed `seat-idle:mac`; a test moves the cause and still finds one. S1 and S2 drive `Seat.item/5`, the step the watch tick calls, not a whole tick. A refill that has not filled the seat by `alert_after` counts as none that applies.

## 4. Figures and gates

- [ ] 4.1 Before 1.1 lands, count the coding share and idle minutes by cause of the 7 days before from the loop's events on the loop host and the Mac, and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the command are written here. {no-behavior: a measurement} {tier: standard}
- [ ] 4.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-each-seat-full-of-coding-sessions --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
