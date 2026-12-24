## 1. The loop enqueues and ends

- [ ] 1.1 Write `coding-loop/FR-556/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/finish_queued_test.exs` with a fixture repository whose queue has proof steps and one without; S1 is red on the base, where the loop records `finish_gate` and waits in `Land.queued/5`. Then add `Land.enqueue/4`, the `queued` outcome (exit 0) and the proof-steps branch of `finish_change/3` and `settle/3` (design D1). Oracle: a loop that skips the gate but still calls `Land.queued/5` holds its slot until the lander's turn, which S1's slot check catches; enqueueing before the review lets S3's queue hold an entry with the pre-review head. {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/finish_queued_test.exs test/lagrange/loop/finish_test.exs test/lagrange/loop/land_queue_test.exs test/lagrange/loop/outcome_test.exs` green, S1 red on the base.

## 2. Returned entries

- [ ] 2.1 After 1.1, write `coding-loop/FR-557/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/landing_repair_test.exs`. Then record the returned entry's step, findings and base in `Gatehouse.OpenSpec.Land`'s store, start the repair run from the watch ahead of equal-priority starts, and re-enqueue on convergence (design D2). Oracle: a watch that orders returned entries after ready changes starts `b` first in S1; a repair that enqueues a new entry instead of replacing leaves two entries for `a` in S2. {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/landing_repair_test.exs` green, S1 red on the base.
- [ ] 2.2 After 2.1, add `land_repairs` to the loop config, the `exhausted` mark and the steward's `drop_exhausted_entry` policy entry with its digest entry (design D3). Oracle: a drop that deletes the branch fails S3's branch check; a count across steps drops an entry returned once on each of three steps.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/landing_repair_test.exs test/lagrange/loop/steward_policy_test.exs` green.

## 3. Stacked starts and a blocked lander

- [ ] 3.1 After 2.1, write `coding-loop/FR-558/S1` to `S3` and `coding-loop/FR-559/S1` first in `packages/lagrange_loop/test/lagrange/loop/stacked_start_test.exs`. Then treat a queued dependency as met for start in the watch, cut from the merge of the queued heads in `cut_from_dependency/3`, record `after:` on the entry and hold it in the lander while a dependency is returned (design D4, D5). Oracle: a cut from the base alone leaves `b` without `a`'s commit in S1; a lander that returns the held dependent in S2 starts a repair run for `b` that has nothing to repair. {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/stacked_start_test.exs test/lagrange/loop/line_test.exs` green, S1 red on the base.

## 4. Figures and gates

- [ ] 4.1 Before 1.1 lands, count from the loop host's events the slot-minutes of the 7 days before on `finish_gate` and land waits and the changes started per day, and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures are written here with the command used. {no-behavior: a measurement} {tier: standard}
- [ ] 4.2 After 1.1, write `coding-loop/FR-560/S1` in `packages/lagrange_loop/test/lagrange/loop/loop_metrics_test.exs`, then add the figures of design D6 to `metrics` and the lander's block to `status`. Oracle: counting only `finish_gate` spans misses the land wait, which S1's 40 minutes include. {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/loop_metrics_test.exs` green.
- [ ] 4.3 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-coding-while-the-train-proves --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
- [ ] 4.4 Seven days after 1.1 lands on the loop host, record the same figures as 4.1, `MEASURED <date>`, against the proposal's targets. Verify: both weeks are written here. {no-behavior: a measurement} {tier: standard}
