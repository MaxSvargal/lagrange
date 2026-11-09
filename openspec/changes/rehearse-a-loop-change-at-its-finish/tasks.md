## 1. Rehearse at the finish

- [ ] 1.1 Write `coding-loop/FR-252/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/finish_rehearsal_test.exs` with the scripted agent and a check that fails `loop.rehearsal` for the change while its `rehearsal.txt` is missing; both red while the finish sends the step's finding to a repair coder. Then add the wrapper of design D1 and D2 around both finish gate runs in `Lagrange.Loop.Runner`, and D3 and D4 in `Lagrange.Loop.Rehearsal`. Verify S1, S2 and `finish_test.exs`. Fault-injection plan: skip the commit after a converged rehearsal; S1 fails on the missing `CHANGE: rehearsal` commit. Oracle: a wrapper that sends the step's finding on to the coder fails S2's prompt assertion.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `{:ok, sha} = Worktree.commit(wt, "#{change}: rehearsal")` became `sha = nil` in `rehearse/4`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_rehearsal_test.exs -- "coding-loop/FR-252/S1 a converged rehearsal is committed and the change lands"

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate rehearse-a-loop-change-at-its-finish --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
