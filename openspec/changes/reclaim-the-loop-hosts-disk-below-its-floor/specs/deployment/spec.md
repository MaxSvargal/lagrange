## ADDED Requirements

### Requirement: `deployment/FR-9183` - under a free-space floor the disk keeper reclaims what the host rebuilds

With `--floor PCT` and the path's free share under PCT, one `lagrange-disk-keeper` pass SHALL, after its `deployment/FR-1682` steps, reclaim under each `--home DIR` and print for each step the MiB it removed and one `removed PATH` line per removal: a directory whose `.git` file names a gitdir that no longer exists, that holds no other checkout and in which nothing changed for `--dead-days` (default 7); each `_build` and `deps` directory beside a `mix.exs`, outside `_loop/warm`, with nothing in it or in its project's top entries changed for `--quiet-days` (default 2); git's aborted `tmp_pack_*`, `tmp_obj_*` and `tmp_idx_*` files under an `objects` directory older than the quiet days; each `DIR/.cache/lagrange-mix/*/deps-*` quiet for the quiet days, taken under its lock; and each `/tmp/lagrange-mix.*` quiet for the quiet days. It SHALL never remove what a live process has as its cwd, root or an open file, anything in a top dot directory of DIR other than that cache, a home under `/srv`, a volume, a database, a bare repository or a checkout whose gitdir exists. When the free share is still under PCT after the pass, it SHALL write `<3>lagrange-disk-keeper: free F% of PATH, under the floor of PCT%` and exit 1, so the failed unit reaches the health pass's failed-unit check (`deployment/FR-1616`). It SHALL NOT walk a git checkout, a bare repository, a directory holding `PG_VERSION` or another file system: of a checkout it SHALL look only at the `_build` and `deps` of its top and of two levels below, at its git directory's aborted files and at `.claude/worktrees*`. At or over the floor it SHALL reclaim nothing but the caches of ended lanes. With `--lanes DIR` and `--lane-reports REPORTS` every pass SHALL, whatever is free, remove each `_build` and `deps` beside a `mix.exs` at the top and two levels below of a checkout `DIR/REPO/lanes/NAME` whose `REPORTS/NAME.report` has `NAME-DONE` or `NAME-LANDED` as its last marker, whatever their age. It SHALL keep them while the unit `lane-NAME.service` runs or a live process has a path of the checkout as its cwd, root or an open file, and SHALL keep the checkout, its commits, a linked `deps` and a `_build` that holds a `*.bundle`. The loop_host role SHALL pass both from the `lane_reports` of the owner's row and neither when the row has none. The loop_host role SHALL pass `lagrange_disk_keeper_floor` (default 25), the two ages and every loop account's home. This lifts, for `/tmp/lagrange-mix.*` under the floor alone, `deployment/FR-1682`'s rule that the keeper removes nothing under `/tmp`.

#### Scenario: a pass under the floor {#deployment/FR-9183/S1}
- **GIVEN** a home with a Mix project whose `_build` and `deps` are 10 days old, a project with a fresh `_build`, one held by a live process, a `_build` with no `mix.exs`, a warm seed's `deps`, a project in a top dot directory, a worktree 10 days old whose gitdir is gone, one that holds a checkout, one 3 days old, a live worktree, a 10-day-old `tmp_pack_*` and a new one, a 10-day-old lagrange-mix deps cache with its lock, and an old and a new `/tmp/lagrange-mix.*`, on a disk 10% free
- **WHEN** the keeper runs with `--floor 25`
- **THEN** the old project's caches, the dead worktree, the old `tmp_pack_*`, the old deps cache and the old scratch are gone, everything else remains, and it writes `<3>lagrange-disk-keeper: free 10% of /, under the floor of 25%` and exits 1

#### Scenario: a pass at the floor {#deployment/FR-9183/S2}
- **GIVEN** the same home on a disk 10% free
- **WHEN** the keeper runs with `--floor 10`
- **THEN** nothing is removed, no reclaim step runs and it exits 0

#### Scenario: the reclaim walks no checkout and no database cluster {#deployment/FR-9183/S3}
- **GIVEN** a repository, a seat and a live worktree, each with an old `_build` beside a `mix.exs` at its top, in `packages/p` and at `a/b/c`, a dead worktree under the repository's `.claude/worktrees`, and a directory with `PG_VERSION` and an old project below it
- **WHEN** the keeper runs under the floor
- **THEN** the caches at the top and in `packages/p` and the dead worktree are gone, and those at `a/b/c` and under `PG_VERSION` remain

#### Scenario: an ended lane's caches go at the next pass {#deployment/FR-9183/S4}
- **GIVEN** lanes with fresh caches whose reports end in the hand-back or the landing, and others that wait at `READY`, were relaunched or refused, run a unit, are held by a live process, hold a bundle or have no report of their name, on a disk over the floor
- **WHEN** the keeper runs
- **THEN** the caches of the first are gone and their checkouts remain, and nothing of the others is removed
