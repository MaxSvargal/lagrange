## 1. Stale locks and pruning

- [ ] 1.1 Write `coding-loop/FR-743/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/slot_lock_gc_test.exs` over a pool built in a temp dir and a pid known dead; S1 is red on the base, which keeps the renamed file. Then remove the renamed file in `Warm.take_lock/2` and the stale files in `Gc`. Oracle: a gc that removes every `take.lock*` removes the live lock of S2. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/slot_lock_gc_test.exs` green.
- [ ] 1.2 After 1.1, write `coding-loop/FR-744/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/slot_prune_test.exs` over pools with git worktrees in a temp dir; S1 is red on the base, which removes nothing. Then prune free slots above the size and pools of absent checkouts in `Gc`, with `--dry-run` in `mix lagrange.loop gc`. Oracle: a prune by age instead of number removes slot 2 of S1 when it is the oldest free slot. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/slot_prune_test.exs` green.

## 2. Rebuild and ownership

- [ ] 2.1 Write `coding-loop/FR-745/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/commit_refusal_rebuild_test.exs` with a stubbed hook and a stubbed rebuild; S1 is red on the base, which parks at the first refusal. Then match the build fault in the runner's commit path and reuse `coding-loop/FR-628`'s rebuild and `coding-loop/FR-630`'s mark. Oracle: a match on any hook output containing `module` rebuilds on the format refusal of S3. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/commit_refusal_rebuild_test.exs` green.
- [ ] 2.2 Write `coding-loop/FR-746/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/slot_in_use_test.exs` with a spawned OS process whose cwd is the slot and a stubbed owner file; S1 is red on the base, which returns the slot. Then add the process check to `Slot.held/1` and the return, and the owner read before each turn and commit in the runner. Oracle: a check of the owner file alone returns the slot of S1. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/slot_in_use_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 After 1.2, run `mix lagrange.loop gc --dry-run` and then `gc` on dev1 for the Lagrange and RESHER loops, and record the stale lock files, the slots and the space before and after, and the runs parked on `redefining module` in the last 7 days, under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the commands are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate prune-and-rebuild-stale-loop-slots --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
