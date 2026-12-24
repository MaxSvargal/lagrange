## 1. Whole-tree checks run on every selection (target: 0 train reds on a tree check flagging a file already on main)

- [ ] 1.1 First confirm the cause: on a fixture repository with a warm scan cache, add a test file and run `mix gatehouse.affected --since-base --explain`; record whether the wildcard test is selected. Then write `testing/FR-1611/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/affected_tree_check_test.exs`, red on the base (S1 not selected). Then add the tag and wildcard rules and the per-app scope (design D1 to D3), and tag `packages/lagrange_loop/test/async_modules_test.exs`. Verify on 178: `lagrange-lane-gate lagrange precommit-step:affected --commit=SHA` green, and the selection line names `tree check`. Oracle: a selection that reads the wildcard from the cache fails S1. {tier: standard}
  Fault-injection: `packages/gatehouse/lib/gatehouse/tests/affected.ex` -- tree checks are not added; S1 finds the check unselected.
  Caught-by: `packages/gatehouse/test/gatehouse/tests/affected_tree_check_test.exs` (`testing/FR-1611/S1`).
  Fault-injection: `packages/gatehouse/lib/gatehouse/tests/affected.ex` -- tree checks of every app are added; S2 finds the second app's check.
  Caught-by: `packages/gatehouse/test/gatehouse/tests/affected_tree_check_test.exs` (`testing/FR-1611/S2`).

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate run-the-whole-tree-checks-on-every-train --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
