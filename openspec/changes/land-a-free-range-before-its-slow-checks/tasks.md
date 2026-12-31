# Tasks

- [x] 1.1 A range without a held path lands before its slow checks, with the tests it reaches in front of the push (`landing/FR-015`; `Gatehouse.HotfixLand`). Verify: `mix test packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs` {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/hotfix_land.ex:284 -- a range without a held path keeps every check
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs:426 -- FR-015/S1 went red
- [x] 1.2 A landing refuses only the test failures its base does not have (`landing/FR-016`; `Gatehouse.Landing.tests/4`). Verify: `mix test packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs` {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/landing.ex:174 -- a failure of the base counts as new
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs:453 -- FR-016/S1 went red
- [x] 2.1 The guards of a task run in one call, and the task ledger runs by name (`coding-loop/FR-12492`; `Lagrange.Loop.TaskGate`, `Gatehouse.StepRun`). Verify: `mix test packages/lagrange_loop/test/lagrange/loop/task_gate_guards_env_test.exs packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_gate_test.exs` {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/task_gate.ex:71 -- a guard without a row counts as passed; packages/gatehouse/lib/gatehouse/step_run.ex:154 -- no ledger by name
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_gate_guards_env_test.exs:118 -- FR-12492/S2 went red
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_gate_test.exs:168 -- FR-12492/S3 went red
- [x] 2.2 The steward leaves a branch a recent batch holds (`coding-loop/FR-12493`; `Lagrange.Loop.Steward.HandbackLand`). Verify: `mix test packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs` {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:310 -- old branches hold a lane, recent ones do not
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs:111 -- FR-12493/S1 went red
