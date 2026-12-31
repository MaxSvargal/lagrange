# Tasks

- [ ] 1.1 A range without a held path lands before its slow checks, with the tests it reaches in front of the push (`landing/FR-015`; `Gatehouse.HotfixLand`). Verify: `mix test packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs` {tier: deep}
- [ ] 1.2 A landing refuses only the test failures its base does not have (`landing/FR-016`; `Gatehouse.Landing.tests/4`). Verify: `mix test packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs` {tier: deep}
- [ ] 2.1 The guards of a task run in one call, and the task ledger runs by name (`coding-loop/FR-12492`; `Lagrange.Loop.TaskGate`, `Gatehouse.StepRun`). Verify: `mix test packages/lagrange_loop/test/lagrange/loop/task_gate_guards_env_test.exs packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_gate_test.exs` {tier: standard}
- [ ] 2.2 The steward leaves a branch a recent batch holds (`coding-loop/FR-12493`; `Lagrange.Loop.Steward.HandbackLand`). Verify: `mix test packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs` {tier: standard}
