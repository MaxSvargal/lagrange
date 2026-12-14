## Why

Owner, 2026-12-13 (translated): "the disk of server 130 is full and we forget to clean it." The root filesystem of the agents host 130 (296 GB) stood at 98% used, 8.2 GB free. The hourly disk keeper (`deployment/FR-1682`) ran every hour and freed 0 MiB; the health pass raised `disk:margin:/home` at 2.8% free and ran the worktree sweep (`coding-loop/FR-1960`), which swept one worktree. The weight was in kinds no pass removes (design.md, `## Evidence`).

## What Changes

- **A floor reclaim in the disk keeper (`deployment/FR-9183`).** With `--floor PCT` and the free share under it, each keeper pass also removes, under every loop account's home and bounded by age: worktrees whose gitdir is gone, the `_build` and `deps` of quiet Mix projects anywhere in the home (not only the sweep's roots and depth), git's aborted temporary pack and object files, quiet lagrange-mix deps caches and quiet `/tmp/lagrange-mix.*` scratch. Never what a live process holds, a warm seed, a top dot directory, `/srv`, a bare repository or a checkout whose gitdir exists.
- **The pass fails while still under the floor.** It writes `<3>lagrange-disk-keeper: free F% of PATH, under the floor of PCT%` and exits 1; the failed unit reaches the orchestrator through the health pass's failed-unit check (`deployment/FR-1616`), beside the existing `disk:PATH` (`coding-loop/FR-1908`) and `disk:margin:PATH` alerts.
- The role passes `lagrange_disk_keeper_floor` (25), `lagrange_disk_keeper_quiet_days` (2), `lagrange_disk_keeper_dead_days` (7) and each loop account's home.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-9183` (added), on top of `deployment/FR-1682` (approved, unarchived) and beside `deployment/FR-1622`.

## Non-Goals

- Whole lane clones that are clean and on a server ref: needs the bare repository of each clone and stays a person's call; the 2026-12-13 lane removed them by hand (design.md).
- Repacking a repository (`git gc`): runs as the repository's owner, not root; named for the orchestrator.
- Installing the worktree sweep for dev2 and claude3 on 130: the role already installs it with each account's checkout rows; the converge of 130 is the fix.
- Container volumes, containers, tagged images, databases, `/srv/git`: never touched.

## Metric

- Free share of `/` on 130: 2% on 2026-12-13 before the lane, 21% after the hand reclaim. Target: never under 25% for longer than one keeper pass without a failed `lagrange-disk-keeper.service` on the orchestrator's board.

## Impact

- The loop_host role of `lagrange_host`: `files/lagrange-disk-keeper`, `templates/lagrange-disk-keeper.service.j2`, four defaults.
- Tests: `packages/lagrange_host/test/loop_host_disk_keeper_test.exs`.
