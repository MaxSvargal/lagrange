## 1. The silence under overload (`testing/FR-12211`)

- [x] 1.1 Write `testing/FR-12211/S1` and `S2` in `packages/gatehouse/test/gatehouse/gates_silent_step_test.exs` and `S3` in `packages/gatehouse/test/gatehouse/gates_overload_test.exs` first, then the `busy:` option of `Gatehouse.Gates.run/2`, `Gatehouse.Gates.Overload.busy?/2` and their wiring in the gate (design.md Decisions 1 to 3). Rung: `escape: the scheduler's timing is the behaviour`. Verify both files. Oracle: with `busy:` ignored, S1's step is stopped. {tier: standard}
  Verify: `mix test test/gatehouse/gates_silent_step_test.exs test/gatehouse/gates_overload_test.exs` in packages/gatehouse, 24 passed
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex:366 -- `busy:` ignored, the rule before this task
  Caught-by: packages/gatehouse/test/gatehouse/gates_silent_step_test.exs:80 -- "a step silent past its silence on a busy seat runs to its end"
