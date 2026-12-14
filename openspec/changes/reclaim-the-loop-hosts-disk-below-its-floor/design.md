## Context

`deployment/FR-1682` gave the loop host an hourly root keeper for host-wide caches and left build caches to the worktree sweep (`deployment/FR-1622`), `/tmp` to the tmpfiles rules and the disk alert to the health pass (`coding-loop/FR-1908`, `coding-loop/FR-1960`). On 2026-12-13 the disk of 130 filled again with every one of those passes running.

## Evidence

Measured on 2026-12-13 by the lane lgdisk130-1213 on 130 (`sudo du -xh`, niced, idle I/O):

- `df /`: 296 G, 272 G used, 8.2 G free (98%). The keeper's journal: every pass `freed 0 MiB` on each step. The health pass: `disk:margin:/home has 2.8% free, under the margin of 12%`, act "the checker ran the worktree sweep".
- The worktree sweep runs for dev1 only (dev2 and claude3 have no `lagrange-worktree-sweep.timer`, as the 2026-11-29 audit of `keep-the-agents-host-disk-free` found) and only finds checkouts up to three levels under four roots; its last pass swept one worktree.
- What the lane removed by hand, each kind rebuildable or dead: 84 worktrees whose gitdir was gone (left by the 2026-12-06 base-repository removal) 12.1 G and 10 clean clones on a server ref 2.0 G; quiet `_build`/`deps` outside the sweep's reach (prepush and lane-gate seats, `~/axonn`, dev2's `orch`, `wt`, `pp`, the loop's `.gate-N` trees) 24.4 G; 24 `/tmp/lagrange-mix.*` 2.9 G older than 2 days that the 3-day tmpfiles rule had not aged; 8 lagrange-mix `deps-*` caches 2.5 G (the shim caps its builds at four and its deps caches not at all); 28 aborted `tmp_pack_*`/`tmp_obj_*` of one repository 2.8 G; a `git gc` of that repository 14.7 G (18 near-identical 564 MB packs).

## Decisions

- **D1. In the keeper, gated by a floor.** The keeper already runs as root over every account, so it can remove files any account wrote in another's tree, which the account-scoped sweep cannot. Under the floor only, so a healthy disk keeps its warm caches.
- **D2. Each kind bounded by age and by liveness.** Quiet 2 days for caches and scratch, 7 days for a dead worktree; any path a live process has as cwd, root or open file is kept, read once per pass from `/proc`.
- **D3. A dead worktree is one whose gitdir is gone** and that holds no other checkout: it can no longer commit, and nothing links into a worktree. A worktree whose gitdir exists is never removed, whatever its age.
- **D4. The alert is the failed unit.** The health pass already reports a failed system unit to the orchestrator; a pass that ends under the floor fails, so no new alert path is added.

## Risks / Trade-offs

- [A quiet project's caches go while a person returns to it] -> one rebuild, and only while the disk is under the floor.
- [A lagrange-mix deps cache in use looks old, since a finished cache never changes] -> taken under its lock only; a busy lock skips it.
- [The walk of every home under the floor is long] -> idle I/O priority and the unit's 30-minute bound, as for the log pass.

## Forward review

### Related changes

- `keep-the-agents-host-disk-free` (`deployment/FR-1682`, `coding-loop/FR-1908`, approved, unarchived): its keeper gains the floor reclaim; its "removes nothing under `/tmp`" rule is lifted for `/tmp/lagrange-mix.*` under the floor alone.
- `reclaim-the-build-caches-of-long-parked-worktrees-and-hold-new-runs-at-a-disk-floor` (`coding-loop/FR-817` to `FR-819`): owns a parked run's worktree caches through gc; the keeper keeps whatever a live process holds and never a worktree whose gitdir exists.
- `prune-and-rebuild-stale-loop-slots`: owns the loop's slots; the keeper leaves `_loop/warm` and drops only quiet `_build`/`deps`.

### Options

Two-way door: `lagrange_disk_keeper_floor: 0` turns the reclaim off; everything it removes is rebuilt by the next build or fetch.

### Load and time budget

Under the floor only: one `find` walk per home at idle I/O priority, one `/proc` read per pass, inside the unit's 30-minute bound.

### Complexity

Four options and five small functions in one script; four role defaults.

### Resource bounds

Bounded by the homes passed and by age: 2 days for caches and scratch, 7 days for a dead worktree.

### Recursion and re-entry

None. A pass over the floor does nothing; the hourly timer never overlaps a running oneshot.

### Failure and degraded mode

A failed removal is the step's `<4>` line and the pass goes on (`deployment/FR-1682`); still under the floor, the pass fails and the health pass reports the unit.

### Security and tenancy

Runs as root over the loop accounts' homes only; never `/srv`, a bare repository, a database, a volume or a path a live process holds.

### Public interface

`lagrange-disk-keeper` gains `--floor`, `--home`, `--quiet-days` and `--dead-days`; the role gains `lagrange_disk_keeper_floor`, `lagrange_disk_keeper_quiet_days`, `lagrange_disk_keeper_dead_days` and `lagrange_disk_keeper_homes`.

### Observability

Each step prints the MiB it removed and one `removed PATH` line per removal to the journal; a pass under the floor ends with `<3>lagrange-disk-keeper: free F% of PATH, under the floor of PCT%` and a failed unit.

### Second and third step

Second: remove whole clean lane clones whose every branch is on a server ref, reading each clone's bare repository. Third: repack a repository whose packs repeat, as its owner.
