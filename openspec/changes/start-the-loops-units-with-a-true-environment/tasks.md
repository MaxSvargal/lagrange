## 1. The unit's environment

- [ ] 1.1 Pass a unit only the variables its caller has a value of, through one helper, and read an empty variable as none (`coding-loop/FR-12292`). Verify: `mix test test/lagrange/loop/hand_run_slot_test.exs` in `packages/lagrange_loop` and `mix test test/lagrange/env_without_kit_test.exs` in `packages/lagrange_resource`. {tier: standard}
