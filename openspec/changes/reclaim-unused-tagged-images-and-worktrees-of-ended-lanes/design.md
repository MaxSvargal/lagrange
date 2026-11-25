## Context

`docker image prune -f` removes dangling images only (`testing/FR-1377` says tagged images are never removed). `testing/FR-1502` adds per-tree images by git object id. A name-tagged image no container uses stays. Worktree removal (`packages/gatehouse/lib/gatehouse/worktrees.ex:22`) trusts only "the base holds the work".

## Decisions

- D1: images use Docker's own `--filter "until=Nh"` with `-a`, which never removes an image a container uses; the keep list is applied by listing images first and skipping kept tags (a kept tag is tagged by name, so `prune -a` cannot be told to skip it; the pass removes by `docker image rm ID` for each listed unused image outside the keep list instead of `prune -a`).
- D2: a lane is live when `ps` shows a `claude -p` whose arguments name the lane; its end is the absence of that process, never a report line.
- D3: `:remove` for an ended lane needs all of: clean `git status`, head on any remote branch, no process cwd under the path.

## Evidence

MEASURED 2026-11-25 on 130.17.17.61 (lane `diskfix2-1125`, report `~/lanes/diskfix2-1125.md`):

- `docker images` listed `lagrange-template-recorder:09673d6dbd1f` 1.8 GB, `axonn-backups-test:latest` 698 MB, `lagrange-pg-upgrade-test:latest` 1.01 GB, all unused by `docker ps -a`; `docker image prune -a -f --filter "until=24h"` printed `Total reclaimed space: 3.276GB` and free disk went 31 GB to 34 GB. The bridge before it (`~/lanes/diskfix-1125.md`) had run `docker image prune -f`: 0 B.
- `rs151-1124` in `~/lanes/resher-base`: process cwd 0, clean, `git branch -r --contains HEAD` listed `origin/lane/rs151t-1125` and `origin/salvage/rs151-1124-1125`, no `claude -p` for it, report without a `DONE` line. `git worktree remove` freed about 1 GB (34 GB to 35 GB free). Fourteen other lane worktrees were each kept for a real reason (dirty, unpushed, live process).
- Idle loop slots (not this change) freed 13 GB the same day.
