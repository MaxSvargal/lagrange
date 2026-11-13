## 1. One turn

- [x] 1.1 Write `coding-loop/FR-351/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/rehearsal_once_test.exs` with a fake agent that counts its starts; S1 is red on the base, where `rehearse` takes one change. Then let `Rehearsal.run/3` take a list and write each record (design D1, D2), and add `rehearse CHANGE...` and `--stale` to `mix lagrange.loop`. Verify S1, S2 and the existing `coding-loop/FR-246` scenarios. Oracle: running the turn once per change fails S1 on the start count; writing records before the outcome is known fails S2.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex -- run one turn per change of the list; then, separately, write each rehearsal.txt before the turn runs
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rehearsal_once_test.exs -- coding-loop/FR-351/S1 fails because the second start of the agent finds no recorded turn; coding-loop/FR-351/S2 finds the early record in place of the old one

## 2. The land

- [x] 2.1 Write `coding-loop/FR-351/S3` first in `ops/test/land_rehearsal_once_test.exs`; red while `Ops.Land.rehearse/3` runs one `rehearse` and one commit per change. Then run one `rehearse` over `LoopRehearsal.pending/2` and one commit (design D3). Verify S3 and the existing land tests. Oracle: one commit per change fails S3 on the commit count.
  Fault-injection: ops/lib/land.ex -- keep the one rehearse run but commit each change's rehearsal.txt in its own "Rehearse NAME" commit
  Caught-by: ops/test/land_rehearsal_once_test.exs -- coding-loop/FR-351/S3 finds two Rehearse commits where it expects one

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate rehearse-each-loop-tree-once --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
