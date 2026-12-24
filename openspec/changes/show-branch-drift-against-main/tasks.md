## 1. The reader

- [ ] 1.1 Write `coding-loop/FR-401/S1` to `S5` first in `packages/gatehouse/test/gatehouse/branches_test.exs` over a scratch repository with a landed lane, an unlanded lane, its remote twin, a stale lane and a conflicting lane; red on `main`. Then add `Gatehouse.Branches.unlanded/1` and the `branches:` settings. Verify S1 to S5. Oracle: `git status` and every ref are unchanged after a run. {tokens: 80000} {tier: standard}
  Fault-injection: the reader counts a remote twin as a second lane, and then reads conflicts with `git merge` in the working tree.
  Caught-by: `packages/gatehouse/test/gatehouse/branches_test.exs` (S1, then S5).

## 2. The report

- [ ] 2.1 Add `mix gatehouse.branches`, whose output names `mix lagrange.lanes` for worktrees. Verify: S1 to S5 pass through the task over the scratch repository, and the exit status is 0. {tokens: 50000}
  Fault-injection: the task deletes a landed branch instead of printing its `git branch -d` line.
  Caught-by: `packages/gatehouse/test/gatehouse/branches_test.exs` (S4).
- [ ] 2.2 Run `mix gatehouse.branches` in Lagrange and compare a row with `git rev-list --left-right --count` and `git merge-tree --name-only`. Verify the counts match. {tokens: 20000} {tier: standard}
  {no-behavior: a one-off comparison; the rule is graded by 1.1}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate show-branch-drift-against-main --strict`. Verify each exits 0. {tokens: 20000} {tier: standard}
  {no-behavior: gate runs; no logic}
