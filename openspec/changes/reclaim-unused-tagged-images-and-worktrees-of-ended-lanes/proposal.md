## Why

On 2026-11-25 the host 130.17.17.61 stood at 94% (18.7 GB free of 296 GB) after the first cleanup bridge of lane `diskfix-1125`. A second bridge, lane `diskfix2-1125`, freed space by hand where no tool does it. Two gaps showed that no approved change closes (evidence in design.md, `## Evidence`):

- **Unused tagged images are never pruned.** `docker image prune -f` removes dangling images only and freed 0 B while `docker system df` showed 3.3 GB reclaimable in four tagged images that no container used (`lagrange-template-recorder:<tree>`, `axonn-backups-test:latest`, `lagrange-pg-upgrade-test:latest`, one more). The reclaim of `testing/FR-1502` removes only images whose tag is a full git object id and only below the Docker VM floor; the tags above are names, and the host is Linux with no VM floor. The one `docker image prune -a -f --filter "until=24h"` the bridge ran freed 3.276 GB and removed only images no container used.
- **A worktree whose lane ended without a report line is never seen as finished.** `Gatehouse.Worktrees.plan/1` (`packages/gatehouse/lib/gatehouse/worktrees.ex:22`) judges a lane worktree removable only when the base holds its work and it is clean; `Gatehouse.Worktrees.Prune` keeps the rest and names a reason (`packages/gatehouse/lib/gatehouse/worktrees/prune.ex:39`). A lane whose process ended without writing a `DONE` or `FAILED` last line, and whose head is on an `origin` branch that is not the base (for example `origin/salvage/rs151-1124-1125`), is clean and safe to remove, but is kept for ever. On 2026-11-25 `rs151-1124` was such a worktree (clean, head on two origin branches, no process, no live `claude -p`).

## What Changes

- **`testing/FR-1552`: the seat prunes unused tagged images by age and by a keep list.** `mix gatehouse.docker.prune` (and the reclaim of `testing/FR-1377` below the floor) removes images no container, running or stopped, uses, that are older than `docker: [image_min_age_h:]` (default 24), and whose tag is not named by a compose file under the repository roots or by `docker: [keep_images:]`. It lists what it removes with sizes, and never runs a prune without the age filter.
- **`testing/FR-1553`: a lane worktree whose lane ended counts as finished.** `Gatehouse.Worktrees.plan/1` judges `:remove` a worktree that is clean, whose head is on a remote branch, that no process has as its working directory, and whose lane has no live process; the lane's end is read from the process table, not from a report line. A dirty, unpushed, in-use or live-lane worktree stays and is named with the reason.

## Non-Goals

- Volumes, running or stopped containers, and the per-tree images of `testing/FR-1502` (their rule stays).
- Loop slots and parked worktrees (`reclaim-the-build-caches-of-long-parked-worktrees-and-hold-new-runs-at-a-disk-floor`).

## Capabilities

### Modified Capabilities

- `testing`: `testing/FR-1552`, `testing/FR-1553` (added).

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex` and a new `Gatehouse.Docker.Prune`; `packages/gatehouse/lib/gatehouse/worktrees.ex` and `packages/gatehouse/lib/gatehouse/worktrees/prune.ex`.
- Matches checked on 2026-11-25 (`git grep` of `openspec/changes` on `origin/main` and the `draft/*` branches): `reclaim-regenerable-docker-images-before-the-floor-refuses` (approved, per-tree images only), `stop-the-docker-reclaim-at-the-floor-and-name-what-it-freed` (draft, never `-a`), `keep-lanes-from-filling-the-disk` (approved, base-held worktrees only). None covers either gap, so this is a new draft.
