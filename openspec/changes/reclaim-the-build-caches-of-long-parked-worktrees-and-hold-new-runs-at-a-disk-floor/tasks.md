## 1. Reclaim the caches of long parks (target: 0 GiB of cache in worktrees parked 24 h or more)

- [ ] 1.1 Write `coding-loop/FR-817/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/gc_parked_cache_test.exs`, with a temp repository, a worktree per scenario, a store row for the parked run with a backdated `inserted_at`, and files as each scenario names; all red on the base, where gc keeps the parked worktree whole. Then add the `{:cache, path, hours, bytes}` action to `Lagrange.Loop.Gc.plan/3` for kept parked worktrees (design D1), its removal in `apply/3`, reading owners as `Gatehouse.WorktreeRemoval` does, and `parked_cache_hours:` in `Lagrange.Loop.Config`. Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/gc_parked_cache_test.exs test/lagrange/loop/gc_parked_test.exs test/lagrange/loop/gc_ttl_test.exs`. Fault-injection plan: drop the `git check-ignore` guard; S3 fails (an unignored `_build` is removed). Second: remove the whole worktree instead of the cache paths; S1 fails (`notes.txt` gone). Third: read idle time from the directory mtime; S2 fails after the test touches the 2 h worktree's files back 30 h. {tokens: 45000} {tier: standard}
  Fault-injection: the `git check-ignore` guard removed from the cache path filter
  Caught-by: `coding-loop/FR-817/S3`

## 2. Report what it freed

- [ ] 2.1 Write `coding-loop/FR-819/S1` first in the same test file, with a file chowned by a stub owner check; red with no report lines. Then print the per-worktree and total lines in the `gc` task of `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` and write the `cache_reclaim` event (design D3). Verify: the test file green. Fault-injection plan: print the total before the removal; S1 fails (free after equals free before). Second: omit the skipped worktree's line; S1 fails on the owner name. {after: 1.1} {tokens: 20000} {tier: standard}
  Fault-injection: the total line printed from the planned bytes before removal
  Caught-by: `coding-loop/FR-819/S1`

## 3. Hold new loops at the floor (target: 0 loops started below the floor)

- [ ] 3.1 Write `coding-loop/FR-818/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_disk_floor_test.exs`, with a reader of free bytes injected as a list of readings and the reclaim of 1.1 stubbed to record its calls; red on the base, which starts the change. Then add the floor rule beside `slot_full/2` in `packages/lagrange_loop/lib/lagrange/loop/watch.ex` reading `Gatehouse.Disk.free/1` of the loop root, the reclaim before the refusal, the warn line, and `disk_floor_gb:` in `Lagrange.Loop.Config` (design D2). Verify: the test file green and `test/lagrange/loop/watch_rank_test.exs`. Fault-injection plan: refuse before the reclaim; S2 fails (the change does not start at 25 GiB). Second: apply the rule to running loops; S1 fails (the running loop is stopped). Third: treat an unreadable disk as zero; a third case in S2 with a `nil` reading fails. {after: 1.1} {tokens: 40000} {tier: standard}
  Fault-injection: the floor rule checked before the reclaim runs
  Caught-by: `coding-loop/FR-818/S2`

## 4. Name it and run it once

- [ ] 4.1 One line each in `packages/lagrange_loop/usage-rules.md` and `packages/lagrange_loop/CHANGELOG.md` for `parked_cache_hours:` and `disk_floor_gb:`, their defaults and their off values. Verify: `git grep -n "parked_cache_hours" -- packages/lagrange_loop/usage-rules.md packages/lagrange_loop/CHANGELOG.md` lists both files. {after: 3.1} {no-behavior: docs} {tokens: 4000} {tier: standard}
- [ ] 4.2 Person, after the change is on the host: run `mix lagrange.loop gc --dry-run` as `dev1` in `~/loops/lagrange` and `~/loops/resher`, read the `would reclaim` lines, then run `mix lagrange.loop gc` and read back with `df -h /` that the total line matches the free space gained. {after: 4.1} {no-behavior: host step} {tokens: 3000} {tier: standard}
