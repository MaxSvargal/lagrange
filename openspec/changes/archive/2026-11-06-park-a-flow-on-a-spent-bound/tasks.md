## 1. Engine

- [x] 1.1 Add `on_bound: :park` to flows: a spent bound opens a gate with the last verdict, and deciding it resumes the step with a fresh bound; verify `engine/FR-561/S1` and `S2`; oracle: removing the declaration fails S1's run with `:verification_exhausted`.
  Fault-injection: `BoundFlows.Park` lost `on_bound(:park)`.
  Caught-by: `test/lagrange/engine/park_on_bound_test.exs` S1 "a flow that parks waits on its spent bound with the last verdict" (1 of 2 failed: the run was `:failed`).
  Fault-injection: `Gates.enqueue/6` dropped `Pipeline.fresh_bound/2`, so a rerun counted against the spent bound.
  Caught-by: `test/lagrange/engine/park_on_bound_test.exs` S1 (1 of 2 failed: 4 tries after the decision instead of 6).

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate park-a-flow-on-a-spent-bound --strict`.
  Verified: 2026-11-05 `mix precommit` passed with 1.1 in, and `openspec validate park-a-flow-on-a-spent-bound --strict` reported the change valid.
