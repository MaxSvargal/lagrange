## Context

See proposal.md, Why. Read on base `3e5c412258`: `seatdisk()` of `lagrange-health-units` runs `du -sxb` and `git count-objects -v` for every seat on every 2-minute pass; the sharing task of `tasks/repo.yml` runs six unbounded `find` walks of the shared directory when the guard finds one unshared entry, and the guard itself reads the whole tree on a settled host; `take_claim` of `lagrange-lane-gate` naps 0.1 s between tries, 3600 times.

## Evidence

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units:170`: `seatdisk()`, the per-seat `du` this change paces.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:196`: the sharing walk of the shared tree, pruned here.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1299`: `take_claim()`, the claim lock's waiter loop.

## Decisions

- D1. The seat cache lives beside the collector's output, as a hidden file the health pass's `*.txt` globs never read. One line per seat, `EPOCH<TAB>PATH<TAB>LINE`, rewritten whole each run, so a seat that is gone drops out. A seat's growth is seen within an hour; the disk keeper and the disk floor still guard the disk itself.
- D2. The prune rests on set-group-ID inheritance: an entry created in a set-group-ID directory of the loop group is born in that group, and the loop's units write with `UMask=0002` (`deployment/FR-565`). The top three levels are always tested, so the drift `deployment/FR-414/S3` and the pool tests place at the checkout's top and one level below it is still repaired. Options: (a) walk only what the role creates (the shared directory and each checkout): misses a hand-made `0755` directory one level down; (b) prune at any depth: a `0644` file at a checkout's top would never be repaired; (c) this. Chosen (c).
- D3. The claim lock stays a directory: `claim_pid`, the stale test and `deployment/FR-1939`'s removal lock read it. The backoff is capped at 2 s so a freed lock waits at most 3 s for its next taker; claims last milliseconds.

- D4. The stamps of the session grant live in the health run directory, so a reboot costs one whole walk. The whole walk once a day repairs a grant something else took away.
- D5. The steward runs the health pass on the tree of `HEAD`, not on its work tree: its checkout is a mirror nobody edits (`deployment/FR-2767` alerts when it moves off), and only the snapshot of the work tree needs the walk. Every other caller of the shim keeps the snapshot.
- D6. The tag `health` holds the disk keeper and the shim's copy, since both carry a part of the same load.

## Risks

- A file written with umask `0022` below a settled directory three or more levels down stays unshared; a pool user can read it but not write it. The slot share of `deployment/FR-525` and the loop's `UMask=0002` cover the paths a pool user writes.
- A seat that balloons within the hour alerts up to an hour late.

## Forward review

### Related changes

- `keep-lanes-from-filling-the-disk` (`coding-loop/FR-2242`): its seat lines are kept as they are.
- `share-only-what-drifted-in-a-loop-host-converge`, `repair-a-shared-tree-in-one-walk-and-write-it-shared`, `bound-the-loop-host-converge-and-name-its-slowest-task` (`deployment/FR-524`, `FR-564`, `FR-577`): drafts that bound the same walk further; this one does not block them.
- `make-the-lane-gate-claim-lock-race-free` (`deployment/FR-1939`): its removal and release rules are unchanged.

### Options

Two-way door: `LAGRANGE_SEATDISK_SECONDS=0` measures every pass as before; removing the prune clause restores the full walk.

### Load and time budget

One `du` per seat and hour instead of 30. A settled converge reads three levels of the shared tree. 20 waiters make about 10 tries a second instead of 200.

### Complexity

One cache lookup in `seatdisk()`, one prune in the share walk and one backoff loop in `take_claim`.
One cache line per seat; the sharing walk reads three levels of a settled tree instead of all of it.
The cache is one line per seat; the share walk tests a fixed three levels plus every unsettled directory below them; the backoff is at most 2 s a nap.

### Resource bounds

A seat line is at most `LAGRANGE_SEATDISK_SECONDS` old. The share walk reads at most three levels of a settled tree. A claim waiter waits at most 360 s. One cache file per loop account in the health run directory, one line per seat clone, rewritten whole each run; the claim backoff is capped at 2 s.

### Recursion and re-entry

None: each walk and each waiter loop is bounded, and a second collector run rewrites the cache whole. A second converge on a settled host reports no change, and a cache older than an hour is measured again. Each walk runs once per pass or converge and calls none of the others.

### Failure and degraded mode

An unreadable or missing cache measures every seat, as before. A `find` that cannot read a directory reports it as before.

### Security and tenancy

No new path outside the health run directory; the cache is written by the collector's root service, as its other files.

### Public interface

New environment variable `LAGRANGE_SEATDISK_SECONDS` (seconds, default 3600).

### Observability

Unchanged: the seat lines and the sharing task's `changed:` lines.

### Second and third step

Move the seat walk out of the health pass altogether: `bound-the-health-pass-to-seconds` (`deployment/FR-2637`).

`deployment/FR-524`, `FR-564` and `FR-577` bound the share walk further once approved: prune the cache, repair in one walk, time-bound the converge.

The drafts `deployment/FR-524`, `FR-564` and `FR-577` bound the converge walk further; this change does not block them.
