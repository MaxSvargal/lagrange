# Tasks

- [x] 1.1 The landing keeps the tree and the base it proved and, after a moved `main`, leaves out the proofs the merge cannot turn red (`landing/FR-009/S4`, `landing/FR-009/S5`; `Gatehouse.HotfixLand`). Verify: `mix test packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs` {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/hotfix_land.ex:219 -- the walk after the merge keeps every proof
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs:139 -- FR-009/S4 went red, and S5 at :166
