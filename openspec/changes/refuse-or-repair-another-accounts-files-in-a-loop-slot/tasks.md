## 1. The prepare names foreign files (target: 0 loops failed by an unnamed file of another owner)

- [ ] 1.1 Test first: `coding-loop/FR-1599/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/slot_foreign_files_test.exs`, with the slot fixture of the existing slot tests and an injected `:uid` that matches no file owner (the `:uid` option of `switch/4`), so no second account is needed. Both are red on the base. Then add the scan and the repair to `packages/lagrange_loop/lib/lagrange/loop/slot.ex` and carry the error into `worktree_failed`. Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/slot_foreign_files_test.exs --max-cases 2` green. Oracle: the base returns `:ok` with a foreign file in place and fails S1. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/slot.ex` -- scan `_build` too; S1 removes a build tree `own_build/2` should handle.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/slot_foreign_files_test.exs` (`coding-loop/FR-1599/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/slot.ex` -- return `:ok` after a failed remove; S2 sees no error.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/slot_foreign_files_test.exs` (`coding-loop/FR-1599/S2`).

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate refuse-or-repair-another-accounts-files-in-a-loop-slot --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}

## 3. Hotfix: a turn owns the slot's deps files (`coding-loop/FR-1979`)

- [x] 3.1 Hotfix (lane slotacct-1202, RESHER on host 130 on 2026-12-02: slots held `deps` and `_build` files of claude3, dev1 and dev2, a claude3 `mix format` failed with File.CopyError "not owner", task 08/10.8 parked needing "chown -R claude3 deps _build"). Test first: `coding-loop/FR-1979/S1` in `packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs`, the turn's `id -u` answering 0 so the test's files stand for another account's, red on the base. Then the as-user script of `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex`, run through `lagrange-as` before the CLI, replaces each such file with its own `cp -p` copy. Verify `cd packages/lagrange_loop && mix test test/lagrange/loop/build_per_account_test.exs` green (6 tests). {tokens: 25000}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex` -- copy with `cp` instead of `cp -p`; the copy's modification time moves and a warm build would recompile.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs` (`coding-loop/FR-1979/S1`, mtime kept).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex` -- scan `_build` beside `deps` (`find deps _build`); the runner's `_build/test` tree becomes the coder's and the next switch removes it (`deployment/FR-494/S2`).
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs` (`coding-loop/FR-1979/S1`, `a.beam` and the `_build/as-dev2` file kept).
  Review (slotacct-1202 review lane): the first cut also took `_build/` files but `_build/as-*`; narrowed to `deps/`, since the coder never writes the runner's `_build/ENV` and every tree it took would be removed at the next switch, the runner's warm build lost each run.
