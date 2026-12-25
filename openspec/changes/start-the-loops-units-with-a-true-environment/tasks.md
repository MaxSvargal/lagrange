## 1. The unit's environment

- [ ] 1.1 Pass a unit only the variables its caller has a value of, through one helper, and read an empty variable as none (`coding-loop/FR-12292`). Verify: `mix test test/lagrange/loop/hand_run_slot_test.exs` in `packages/lagrange_loop` and `mix test test/lagrange/env_without_kit_test.exs` in `packages/lagrange_resource`. {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/child.ex:53 -- pass every name as a bare `--setenv NAME`, set or not.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/hand_run_slot_test.exs:241 -- "a unit gets no variable the watch holds as nil" and "... as \"\"" (`coding-loop/FR-12292/S1`).
