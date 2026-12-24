## 1. Stranded branches

- [ ] 1.1 Write `coding-loop/FR-2127/S1` to `S4` in `packages/lagrange_loop/test/lagrange/loop/stranded_test.exs` over a bare repo with the branches the scenarios name, then add `Lagrange.Loop.Stranded.scan/2` (cherry, age, claim, run and worktree reads) and call it from the steward pass to open and close items through `Inbox`. Verify line: the four scenarios pass. {after: none} {tokens: 90000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stranded.ex -- treat a branch with a claim ref as unnamed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stranded_test.exs -- an open loop or lane keeps a branch silent

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate name-the-branches-stranded-with-commits-main-lacks --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.1} {tokens: 10000} {tier: standard}
