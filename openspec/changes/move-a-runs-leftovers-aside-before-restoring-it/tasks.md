## 1. Move the leftovers aside

- [ ] 1.1 Write `coding-loop/FR-494/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/restore_leftovers_test.exs` with a fixture repository, a kept ref and an untracked file; S1 is red on the base, where `Worktree.restore/2` returns the cherry-pick refusal. Then add the leftover search and move of design D1 to D3 and the return shape of D5 to `Lagrange.Loop.Worktree.restore/2`, and `leftovers_dir/1` to `Lagrange.Loop.HostProfile`. Verify S1 to S3 and the existing `worktree` tests. Oracle: moving every untracked file, not only those the ref adds, fails S1 on an unrelated file left in place; removing a different file without moving it fails S1 on the kept copy. {tier: standard}
  Verify: `MIX_ENV=test mix test test/lagrange/loop/restore_leftovers_test.exs` in `packages/lagrange_loop`; `mix precommit` exit 0.
  Fault-injection: planned - skipping the identical-content check (always move) fails S2 on the kept directory being empty; making a failed rename return `:ok` fails S3 on exit status.
  Caught-by: planned - `restore_leftovers_test.exs` `coding-loop/FR-494/S1`, `S2`, `S3`.
- [ ] 1.2 After 1.1, write `coding-loop/FR-494/S4` first in the same test file with a scripted overflow run; it is red on the base, where `:ok = Worktree.restore(...)` raises a `MatchError`. Then make both callers in `Lagrange.Loop.Runner` take the new return, record the `leftovers_moved` event and show the moved files in `Lagrange.Loop.Status`. Verify S4, S1 to S3 and the whole `packages/lagrange_loop` suite. Oracle: matching only `:ok` in the overflow caller fails S4 with the `MatchError`; recording the event only on the answer path fails S4 on the log. {tier: standard}
  Verify: `MIX_ENV=test mix test test/lagrange/loop/restore_leftovers_test.exs` and the package suite; `mix precommit` exit 0.
  Fault-injection: planned - reverting the overflow caller to `:ok =` fails S4; dropping the event fails S1 on the log line.
  Caught-by: planned - `restore_leftovers_test.exs` `coding-loop/FR-494/S4`, `S1`.

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate move-a-runs-leftovers-aside-before-restoring-it --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
