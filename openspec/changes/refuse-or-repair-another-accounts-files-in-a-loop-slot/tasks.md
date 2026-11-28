## 1. The prepare names foreign files (target: 0 loops failed by an unnamed file of another owner)

- [ ] 1.1 Test first: `coding-loop/FR-1599/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/slot_foreign_files_test.exs`, with the slot fixture of the existing slot tests and an injected `:uid` that matches no file owner (the `:uid` option of `switch/4`), so no second account is needed. Both are red on the base. Then add the scan and the repair to `packages/lagrange_loop/lib/lagrange/loop/slot.ex` and carry the error into `worktree_failed`. Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/slot_foreign_files_test.exs --max-cases 2` green. Oracle: the base returns `:ok` with a foreign file in place and fails S1.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/slot.ex` -- scan `_build` too; S1 removes a build tree `own_build/2` should handle.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/slot_foreign_files_test.exs` (`coding-loop/FR-1599/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/slot.ex` -- return `:ok` after a failed remove; S2 sees no error.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/slot_foreign_files_test.exs` (`coding-loop/FR-1599/S2`).

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate refuse-or-repair-another-accounts-files-in-a-loop-slot --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs}
