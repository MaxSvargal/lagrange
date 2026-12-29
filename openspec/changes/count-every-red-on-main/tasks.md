## 1. The proof of main counts every red (`testing/FR-2080`)

- [x] 1.1 Write `testing/FR-2080/S4` first in `packages/gatehouse/test/gatehouse/tests/unrelated_reds_test.exs`, then make `Gatehouse.Tests.UnrelatedReds.reached/3` return every file for an empty diff (design.md Decision 1). Rung: `case`. Verify the four scenarios and the gatehouse tests of the lane runner. Oracle: without the clause, S4's second proof excuses the file. {tier: standard}
  Verify: `mix test test/gatehouse/tests/unrelated_reds_test.exs` in packages/gatehouse, 5 passed
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/unrelated_reds.ex:83 -- an empty diff reaches no file, the rule before this task
  Caught-by: packages/gatehouse/test/gatehouse/tests/unrelated_reds_test.exs:75 -- "a red on the base's own tree counts in every proof of it"

## 2. The guard step's message

- [x] 2.1 Make `Ops.Gates.Runs.tree_guards/0` raise with its suite's output from the first failure on, and with the whole output when no failure is found, with a test in `ops/test/gates/tree_guards_test.exs`. Rung: `case`. Verify `mix test test/gates/tree_guards_test.exs` in `ops`. {tier: standard}
  Verify: `mix test test/gates/tree_guards_test.exs` in ops, 5 passed
  Fault-injection: ops/lib/gates/runs.ex:501 -- the output before the first failure stays
  Caught-by: ops/test/gates/tree_guards_test.exs:64 -- "a red run is told from its first failure on"
