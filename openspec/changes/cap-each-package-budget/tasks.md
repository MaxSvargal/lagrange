## 1. The check

- [ ] 1.1 Write `gates/FR-1581/S1` to `S3` first in `packages/gatehouse/test/gatehouse/package_budget_test.exs` over fixture packages; red today. Then add `packages/gatehouse/lib/gatehouse/package_budget.ex` (design D1, D3), the `modules` and `lib_lines` measures in `packages/gatehouse/lib/gatehouse/complexity.ex` (design D2), and register the check in `.gatehouse.exs`. Verify the file and `complexity_test.exs` pass. {tokens: 35000} {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/package_budget.ex -- compare with `>=`: S2 fails on a package at its row
  Oracle: a check that never blocks passes S2 and fails S1.

## 2. The rows

- [ ] 2.1 Run `mix gatehouse.complexity --write` to record both rows in every `packages/*/complexity.ceiling`. Verify the gate passes on the tree. {after: 1.1} {no-behavior: ceiling data} {tokens: 8000} {tier: standard}
- [ ] 2.2 Run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs} {tokens: 5000} {tier: standard}
