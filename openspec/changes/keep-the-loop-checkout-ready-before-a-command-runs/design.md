## Context

The watch moves its checkout with `Pin.advance/4`
(`packages/lagrange_loop/lib/lagrange/loop/pin.ex:58`), which fetches
deps on a `mix.lock` change and exits 75 so the service restarts it.
`Land.follow/3` (`packages/lagrange_loop/lib/lagrange/loop/land.ex:160`)
and the after-landing step move the same checkout with no fetch, and
the converge's setup fetches only when its own stamp differs
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:212`).
Each delivery runs `mix lagrange.loop deliver RUN` in its own unit
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1914`); Mix compiles
a stale project under `_build/<env>`'s lock before the task runs, so
deliveries after a move wait on one another. `coding-loop/FR-509`
(`end-and-repair-parked-runs`) made a waiting command print the lock's
holder.

## Goals / Non-Goals

**Goals:** deps match the lock within one tick of any move; one
compile per move; deliveries run side by side; a failed fetch is named
and does not stop the loop.

**Non-Goals:** moving the pin; the converge's own setup; a command a
person runs before the next tick.

## Decisions

- **D1. Diagnose first.** Task 1.1 reads dev1's delivery units of
  2026-11-22 and `BuildLock.holder/1` lines to tell whether they waited
  on Mix's compile of the stale project or on a gate in the resumed
  turn. The tests of `coding-loop/FR-742` model the path found; a path
  this design does not cover becomes an SCR before code.
- **D2. One stamp, three writers.** `deps/.lagrange-lock` holds the
  sha256 of the `mix.lock` a fetch succeeded on. The watch, `Pin` and
  `setup` write it; only the watch reads it. *Alternative:* parse Mix's
  own lock check. Rejected: it needs the deps loaded, which is what
  fails.
- **D3. The check runs at the tick, not at the move.** Every mover
  would need its own hook; one check at the start of the tick catches
  them all, including a person's pull.
- **D4. Run on when the fetch fails.** The decision of 2026-11-22: one
  `deps:` item, a `status` line and `--no-deps-check` on the commands
  the watch starts, never a held loop.
- **D5. The watch compiles, deliveries do not.** After a move the watch
  runs `mix compile` once under the build lock and records the commit;
  it starts deliveries on that commit with Mix's compile skipped
  (`MIX_NO_COMPILE`-style flag passed by the unit, the exact flag picked
  in 2.2 from what Mix offers). A failed compile falls back to today's
  behaviour.

## Risks / Trade-offs

- [A tick pays a `deps.get` it did not need] -> only on a stamp
  difference, one per lock move.
- [A delivery on a skipped compile runs stale code] -> it starts only
  on the commit the watch built; any other commit compiles as now.
- [`--no-deps-check` runs on mismatched deps] -> only while the item is
  open, which is the operator's manual practice today, and the item
  names it.

## Migration Plan

The first tick after landing finds no stamp, fetches once and writes
it; the next converge's setup writes it too. Rollback: revert; the
stamp file is ignored.

## Open Questions

None; the question was decided on 2026-11-22 (proposal, Decisions).

## Reuse record

- `Lagrange.Loop.Pin.advance/4`, `deps_get/1`, `item/4` and the exit-75
  restart (`coding-loop/FR-319`, `FR-569`).
- `Lagrange.Loop.BuildLock.holder/1` and its wait report
  (`coding-loop/FR-509`).
- `Lagrange.Loop.Inbox.alert/3` and `close/2` for the `deps:` item.
- `Lagrange.Loop.Watch` `start_delivery/3` and `systemd_run/5`.
- `loop_host/tasks/repo.yml`'s setup stamp, mirrored, not replaced.

## Forward review

### Related changes

- `end-and-repair-parked-runs`: `coding-loop/FR-509`, the build lock's
  holder line.
- `size-the-loop-database-by-its-run-units`: `coding-loop/FR-733`, the
  `answers` share deliveries run under.
- `prune-and-rebuild-stale-loop-slots`: the slots' own builds; this
  change covers the watch's checkout only.

### Options

No new setting. Two-way door.

### Load and time budget

One sha256 of `mix.lock` per tick; one `deps.get` per lock move; one
compile per commit move, which the first delivery pays today anyway.

### Complexity

O(1) per tick.

### Resource bounds

One fetch and one compile at a time per checkout, under its build lock.

### Recursion and re-entry

A tick that finds the build lock held waits with `BuildLock`'s report;
a fetch that restarts the watch resumes at the next start.

### Failure and degraded mode

A failed fetch: D4. A failed compile: deliveries compile for
themselves, as now.

### Security and tenancy

n/a; the fetch uses the checkout's own `mix.lock` sources.

### Public interface

The stamp file `deps/.lagrange-lock`, the `deps:` item and its
`status` line. Compatible.

### Observability

`status` names a failed fetch and a failed compile; the log names each
fetch and compile with the commit.

### Second and third step

The slots of `prune-and-rebuild-stale-loop-slots` can read the same
stamp when they warm.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/pin.ex:58-110`,
`packages/lagrange_loop/lib/lagrange/loop/land.ex:160`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:80-83`,
`packages/lagrange_loop/lib/lagrange/loop/build_lock.ex:1`.
