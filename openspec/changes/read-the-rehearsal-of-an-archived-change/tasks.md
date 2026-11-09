## 1. Read the archived rehearsal

- [ ] 1.1 Read the archive. Write `coding-loop/FR-246/S4` first in `ops/test/gates/loop_rehearsal_test.exs`, red against the current step. Then make `Ops.LoopRehearsal` read `openspec/changes/archive/*-NAME/rehearsal.txt` when the open directory has none. Verify the loop_rehearsal tests. Oracle: an archived change whose rehearsal records the tree passes; one recording another tree fails.

## 2. Gates

- [ ] 2.1 Run the gates. Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
