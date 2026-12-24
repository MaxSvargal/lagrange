## Context

`lagrange-health-units --disk` (`coding-loop/FR-2633`, `deployment/FR-2637`) and `lagrange-disk-keeper` (`deployment/FR-1682`, `FR-9183`) are the two long walkers of a loop host. Each already skips what it can prove unchanged (a seat's top directory, `.git` and pack mtimes; the log step's depth rule). What neither had was a wall, a resume point or a way to know of the other.

## Decisions

- **D1. One `flock` file for both.** `/run/lagrange-walk.lock`, opened on fd 9. The disk pass takes it without waiting (its timer is short and the next try costs nothing); the keeper waits, because its hourly slot is the only one. A host with no `flock` or no writable `/run` runs unlocked, as before.
- **D2. A bound in seconds, with a resume point in the data.** The disk walk orders seats by their last measure time, so the one left over is first next time; the keeper keeps a cursor (the top entry to start at) and the round's records under its state directory. A pass always does one seat, entry or record, so a wall of 0 still advances.
- **D3. An hourly budget, not only a pass wall.** Three 5-minute passes would be 15 min an hour. `DIR/.walk-budget-disk` holds the hour's start and seconds spent; a pass past 540 s measures nothing and reprints. The keeper runs once an hour, so its wall is its budget.
- **D4. The mix deps caches wait for the round.** Whether a deps cache is linked by a `_build` is known only from the records of every entry, so the keeper reclaims them in the pass that finishes the round of a home.
- **D5. A seat or tree skipped on its stamps** stays as `coding-loop/FR-2633` has it; no new skip is sound for the keeper's reclaim, whose answers change with time and not with the tree.

## Risks / Trade-offs

- [A first tree longer than the budget never finishes] -> it is `unread` as before; the 600 s timeout is unchanged.
- [A keeper entry larger than the wall overruns it] -> a pass stops between records of an entry too, so the overrun is one record.
- [The rolling hour can hold two budgets across the window's edge] -> at most 18 min in the worst hour, and the mean stays under 10.
