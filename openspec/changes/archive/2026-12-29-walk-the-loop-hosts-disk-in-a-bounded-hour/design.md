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

## Forward review

### Related changes

`keep-the-agents-host-disk-free`, `keep-the-disk-keeper-out-of-worktrees` and `reclaim-the-loop-hosts-disk-below-its-floor` wrote the keeper and what it may remove. This change keeps their rules and bounds only the time and the disk reads of a pass.

### Options

Two-way door: the lock, the wall and the cursor live in two scripts and two state files; removing the state returns the full pass.

### Load and time budget

MEASURED 2026-12-24 on the loop host: a keeper pass took 27 minutes and the hourly `du` kept the disk at 100 % busy. The wall ends each at 540 s, and the two never walk together. MEASURED 2026-12-24: the snapshot of 1512 processes took 26.6 s with a fork per process and 0.2 s with one `find`.

### Complexity

O(entries of the home directory) over the passes of one cycle; one pass walks what fits its wall.

### Resource bounds

One `find` or `du` at a time under the walk lock. State is one cursor and one records file per home. A crash leaves the last cursor, so the next pass redoes at most one entry; the kernel frees the lock.

### Recursion and re-entry

A second pass waits for the lock and exits 75 when it stays held. A pass starts no other pass.

### Failure and degraded mode

A pass that ends at its wall frees less and the next one goes on from the cursor. A lost cursor starts the cycle again. A lock held past the wait skips the pass with exit 75, and the health floor still reports low disk.

### Security and tenancy

n/a: both scripts read and remove build output of the loop accounts only, under the rules the keeper already had.

### Public interface

n/a: no command, option or unit is renamed. The wall, the state directory and the lock path are environment settings with defaults.

### Observability

`/run/lagrange-health/.walk-budget-disk` holds the seconds the last walk took, at most 540. The keeper prints what it freed and the free space; `lagrange-health` alarms under the floor.

### Second and third step

At ten times the entries a cycle takes more passes, each still bounded. The next step is to tell the keeper which lanes landed, so it needs no walk to find them.
