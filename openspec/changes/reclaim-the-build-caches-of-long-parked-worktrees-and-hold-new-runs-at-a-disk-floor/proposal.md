## Why

On 2026-11-24 the owner's host 130.17.17.61 was at 99% (5.4 GB free of 296 GB), and `mix lagrange.loop gc --dry-run` as `dev1` removed nothing: every worktree under `/home/dev1/loops/_loop/worktrees` belongs to a parked run and is listed `(kept)`. That is what the code says. `gc` (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1428`) plans with `Lagrange.Loop.Gc.plan/3`, whose `classify/6` skips every worktree a parked loop uses and every parked run's branch before any rule, the age rule of `coding-loop/FR-353` included (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:92-96`), and lists those loops as `parked ... (kept)` (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:79`, `coding-loop/FR-374`). Keeping a parked run's source is right: its answer resumes in that worktree. Keeping its `_build` and `deps` is not needed: they are rebuilt from the lock and the source.

Measured read-only (design.md, `## Evidence`): the worktrees hold 65.8 GiB, and 53.3 GiB of it (81.0%) is `_build` and `deps`. The worktrees of runs parked for a day or more hold 37.0 GiB of those caches. Nothing else stops the loop before the disk fills: the watch's start rules check a pause, claims, priorities, stream cost, the slot pool and the machine's limit (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:452`) and never the free disk, and the disk floor of `Gatehouse.Disk` (`packages/gatehouse/lib/gatehouse/disk.ex:17`, `testing/FR-1057`) refuses a gate only after the run has made its worktree and its build.

### Open drafts and approved changes matched

- `keep-a-hosts-workspace-under-a-ceiling` (approved, `coding-loop/FR-352`, `FR-353`, `deployment/FR-357`): ages out worktrees of no live run; a parked run's worktree is outside it by `coding-loop/FR-374`. Not extended: approved, and its rule removes whole worktrees.
- `keep-lanes-from-filling-the-disk` (approved, `testing/FR-1057`): the free-space floor of a gate run, `mix gatehouse.disk` and `mix gatehouse.lanes.prune`. Reused here: the loop's floor reads `Gatehouse.Disk.free/1`; it does not change the gate's floor.
- `heal-gate-environment` (approved, `testing/FR-1377`), `reclaim-regenerable-docker-images-before-the-floor-refuses` (approved, `testing/FR-1531`, `FR-1503`) and the draft `stop-the-docker-reclaim-at-the-floor-and-name-what-it-freed` (`draft/docker-floor-1123`, `testing/FR-1517`): Docker disk only. Not extended: none of them reads a worktree.
- `free-the-slots-parked-loops-hold` (approved, `coding-loop/FR-587`): a parked loop gives back its warm slot. Slots stay out of this change; it reads only worktrees that are not slots.
- No open draft on `origin/draft/*` or `origin/land/*` reclaims a parked worktree's caches or holds new runs at a disk floor (searched 76 branches on 2026-11-24 for disk floor, free disk, rebuildable and parked `_build`).

## What Changes

- **`coding-loop/FR-817`: gc reclaims the rebuildable caches of a worktree parked longer than a bound.** For a worktree it keeps for a parked run, idle longer than `loop: [parked_cache_hours:]` (default 24), `gc` removes the `_build` and `deps` directories at the worktree's root and under `packages/*` and `apps/*`, only those git reports as ignored, and only while no turn holds the worktree. Every tracked file, every untracked file that is not ignored, the index, the branch and the run's kept ref stay. A path owned by another account is skipped and named, as `coding-loop/FR-511` does. `--dry-run` lists what it would remove with sizes. An answer that resumes the run rebuilds the caches by its normal compile.
- **`coding-loop/FR-818`: the watch holds new runs below a disk floor and warns before it.** Before it starts a loop, the watch reads the free disk of the loop root's volume. Below `loop: [disk_floor_gb:]` (default 10) it first runs the FR-817 reclaim with no age bound for the oldest parks until free is at twice the floor, then reads again, and if still below starts no new loop and gives each ready change the wait reason `disk: N GiB free, below the floor of F GiB`. Below twice the floor it prints one `warn: disk` line per tick that names the free space and the largest parked caches. Answers to parked runs and running loops are not stopped.
- **`coding-loop/FR-819`: the reclaim reports what it freed.** Each reclaimed worktree prints one `reclaimed caches of PATH (parked Nh): X GiB` line and the pass ends with a total and the free disk before and after; the watch records the same as one `cache_reclaim` event, so the inbox and the steward can read it.

## Non-Goals

- Removing a parked run's worktree, branch, kept ref or any source file: `coding-loop/FR-374` stays as is.
- Warm slots and the warm seed (`start-loop-worktrees-from-a-warm-build`), the gate's own floor (`testing/FR-1057`) and Docker disk (`testing/FR-1377`, `FR-1502`, `FR-1517`).
- The 39 entries under the worktrees root that no parked loop names (7.3 GiB); `coding-loop/FR-352` and `FR-353` cover them.
- Running `gc` on the host now: a person runs the first real pass (task 4.1).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-resources`: `coding-loop/FR-817`, `FR-818`, `FR-819` (added). They narrow nothing in `coding-loop/FR-374`: the worktree and its branches stay.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/gc.ex`: a `{:cache, path, hours, bytes}` action in `plan/3` for kept parked worktrees and its removal in `apply/3`.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: the `gc` report lines and total.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: the floor rule beside `slot_full/2`, the warn line and the `cache_reclaim` event.
- `packages/lagrange_loop/lib/lagrange/loop/config.ex`: `parked_cache_hours:` and `disk_floor_gb:`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/gc_parked_cache_test.exs`, `packages/lagrange_loop/test/lagrange/loop/watch_disk_floor_test.exs` (new).
- `packages/lagrange_loop/CHANGELOG.md`, `packages/lagrange_loop/usage-rules.md`: the two settings.

## Consumers

- None in code: the change is inside lagrange_loop's gc and watch. Every product's loop on a host gets the reclaim on its next `gc` and the floor on its next watch tick. Escape hatches: `parked_cache_hours: nil` turns the reclaim off and `disk_floor_gb: 0` turns the floor off.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Rebuildable cache held by worktrees parked 24 h or more on 130.17.17.61 | 37.0 GiB (MEASURED 2026-11-24) | 0 GiB after each gc |
| Host disk use with the loop running | 96% to 99% (MEASURED 2026-11-24) | under 90% |
| New loops started below the floor | not checked | 0 |
| gc passes that free space without naming how much | every pass | 0 |
