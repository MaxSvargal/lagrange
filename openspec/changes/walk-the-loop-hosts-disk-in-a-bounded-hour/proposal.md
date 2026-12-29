## Why

On 2026-12-24 the loop host 178 (rotational disk, bfq, about 700 IO/s in all) had `lagrange-health-disk.service` 18 minutes into one pass and `lagrange-disk-keeper.service` 27 minutes into one pass at once: 1 285 and 245 read operations in 8 s, beside the health pass's own 1 304. The disk pass starts 10 min after the last one ends and the keeper hourly, so the host walks its trees nearly all day. Both run at the idle I/O class, which only orders them behind others; two idle walkers still share the disk.

Why `coding-loop/FR-2633` ("a seat at most once an hour") still gives an 18 minute pass: it bounds how often a seat is measured, not how long one pass takes. When an hour expires the pass measures every seat whose top directories changed (a live seat's always do) with `du -sxb` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units:234`), one after the other, under a 600 s timeout each, and nothing stops the pass between seats. `deployment/FR-2637` bounds the health pass, not this walk. The keeper's log step is bounded (`deployment/FR-2300`), but below the floor of `deployment/FR-9183` its reclaim walk reads every home whole, then `find`s, `du`s and removes, with no wall; and the two walks share nothing, so they overlap.

What `mix lagrange.loop health` reads: its units directory, the mirrors' refs and the steward checkout's git state; that is the unit's `deployment/FR-9365` work and not changed here.

## What Changes

- **One walk at a time (`deployment/FR-9393`).** The disk walk and the keeper take the host's walk lock, `/run/lagrange-walk.lock`. A disk pass that finds it held ends with `skipped` and no stamp, and the timer tries again after its rest. A keeper pass waits for it up to 900 s, inside its unit's 30 minutes, and exits 75 past that.
- **A walk is bounded and resumes.** The disk pass measures the seat measured longest ago first and stops at its deadline (300 s) or the hour's budget (540 s, kept in `DIR/.walk-budget-disk`); a seat it did not reach keeps and reprints its last line, so no finding is lost, and is the first of the next pass. The first tree of a pass may run to 600 s or the budget left, so the walk always advances. The keeper's reclaim goes one top entry of a home at a time from the entry the last pass stopped at, stops after 540 s, and keeps the round's records so the mix deps caches, which need every `_build` link, are reclaimed once a pass finishes the round.

## Non-Goals

- Lowering what is checked: every seat line and every reclaim stays; only when it happens moves.
- The health pass's own boot and reads (`deployment/FR-9365`), and `deployment/FR-524`, `FR-564`, `FR-577`.
- A memory limit, and any host: the fix lands with the next converge.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-9393` (added), beside `deployment/FR-2637`, `deployment/FR-2300` and `deployment/FR-9183`; `coding-loop/FR-2633` keeps its hourly rule.

## Metric

- Walking per hour per unit on 178 (the walk lock held by each unit, summed over an hour): over 18 min each on 2026-12-24. Target: under 10 min, never both at once.

## Impact

- `lagrange_host`: `priv/ansible/roles/loop_host/files/lagrange-health-units`, `priv/ansible/roles/loop_host/files/lagrange-disk-keeper`.
- Tests: `packages/lagrange_host/test/loop_host_health_seat_disk_incremental_test.exs`, `packages/lagrange_host/test/loop_host_disk_keeper_test.exs`.
