## 1. The merged fork

- [x] 1.1 Write `verification/FR-1003/S8` first in `packages/gatehouse/test/gatehouse/base_ref_test.exs`, red where `Base.changes/2` lists the upstream's file. Then make `Gatehouse.Base.fork/2` return an unreferenced merge commit of the two forks by D1 when neither descends from the other, and the local fork when the merge conflicts. Verify S6, S7 and S8 and `packages/gatehouse/test/gatehouse/base_ref_test.exs`. Oracle: the upstream-only file is absent from `changes/2` and `git for-each-ref` lists no new ref. {tokens: 40000}
  Fault-injection: packages/gatehouse/lib/gatehouse/base.ex -- `merged/3` returning `fork` instead of the merge commit
  Caught-by: packages/gatehouse/test/gatehouse/base_ref_test.exs -- "leaves out the commits of both sides when the branch merged them"

## 2. Gates

- [x] 2.1 Run `mix gatehouse.run precommit --base origin/main`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate exclude-both-forks-of-a-diverged-base --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
