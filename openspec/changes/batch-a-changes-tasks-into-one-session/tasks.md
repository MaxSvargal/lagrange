## 1. The rule

- [ ] 1.1 Write `coding-loop/FR-347/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/batch_change_test.exs` over a fixture change with a fake agent; S1 is red on the base, where `Batch.refusal/5` refuses the disjoint task. Then pass the task's change to `Batch.refusal/5` from `Runner` and `Plan`, and skip the write-set test when it equals the batch's change. Verify S1 to S3 and the existing `coding-loop/FR-051` scenarios. Oracle: skipping the write-set test for every change fails S3; skipping the budget check fails S2.

## 2. The figures

- [ ] 2.1 Seven days after landing, read `mix lagrange.loop status` and the `rotated` reasons on the loop host and record ramp-up and tokens per closed task, the write-set share of rotations and first pass under this task with `MEASURED <date>`, against the targets of the proposal. {no-behavior: a measurement}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate batch-a-changes-tasks-into-one-session --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
