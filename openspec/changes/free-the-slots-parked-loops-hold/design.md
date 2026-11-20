## Context

See proposal.md, Why. The code paths:

- `Lagrange.Loop.Runner` creates the loop row (`worktree` nil, outcome
  nil) and then calls `Worktree.create/5` with `slots:` and `owner:` and
  no `:waiting`.
- `Worktree.slotted` calls `Slot.wait/3`, which retries `Slot.take/2`
  every 5 s with no bound, so the live row counts as a running loop for
  as long as the pool is full.
- `Runner.release_slot/2` keeps the slot when the outcome is `waiting` or
  `stalled`, or when `Gc.parked?/2` is true. `Gc`'s sort keeps those loops
  too.
- `Watch.room/1` subtracts `length(ctx.live)`, every live row, from the
  limit.
- `Runner.restore_worktree/5` (`coding-loop/FR-375`) uses the loop's
  recorded worktree when the directory exists. For a slot that another
  loop now holds, the directory always exists.

## Goals / Non-Goals

**Goals:** no slot is held by a loop that waits on a person; a loop that
cannot get a slot says why and stops counting; the watch never fills the
limit with loops that cannot run.

**Non-Goals:** the pool's size, the withdraw and expiry of parked runs
(`end-and-repair-parked-runs`), and the gate seat.

## Decisions

### D1. Wait with holders, then stall with a cause that is not the task's

`Slot.wait/3` gains `:deadline_ms` and returns `{:error, :timeout}`
past it. Its `:waiting` callback receives the holders: `Slot.held/1`
joined to the loop rows, with each one's open parked run and the first
line of its ask. The runner passes a callback that records a
`slot_wait` event and prints one journal line, and calls it again only
when the holder set changes.

On a timeout, the loop ends `stalled` with a `slot_timeout` event. The
cause is recorded as not the task's own (`coding-loop/FR-442`), so the
watch starts the change again once a slot is free.

Alternative: wait forever but drop out of the count. Rejected: a unit
still sleeps and holds a BEAM, and the reason for the wait goes unseen.

### D2. The slot goes back at the park, the diff stays under the kept ref

A park already writes the run's kept ref (`refs/loop/<run>/<task>`) and
keeps the branch. `release_slot/2` drops its parked clause: once the
kept ref holds the tree, the slot is returned (detached at the base,
owner file removed) and a `slot_returned` event names the run. `Gc`
returns a slot whose holder's only claim on it is a parked run, for
loops that parked before this change.

The loop's `worktree` field keeps the slot path as history. The answer
does not trust it.

Alternative: keep the slot but let another loop borrow it. Rejected:
two loops would share one checkout, and the parked one's tree would be
overwritten anyway.

### D3. An answer takes a slot like a new loop

`restore_worktree/5` treats a slot path as missing unless the slot's
owner file names this loop. With a pool, it takes a slot through the
same wait as D1 (owner: the loop id). It switches the slot with
`{:checkout, branch}` when the branch exists, else `{:create, branch,
ref^}`, else `{:create, branch, base}`, exactly the order of
`coding-loop/FR-375`. It records the new path on the loop row and in
the `worktree_restored` event. On a timeout the answer leaves the run
`waiting` with its decision, so the watch delivers it later
(`coding-loop/FR-462`).

### D4. The watch's room is slots, then the limit

`Watch.live/1` marks each live loop `holds_worktree?` (its `worktree`
is set and, for a slot, the owner file names it). `room/1` subtracts
only those. A repository with a pool gets a second bound: the free slots
of its pool. When that is 0, every startable code change waits with
`no free slot of <pool>: <n> held by parked loops (<ids>), <m> by
running loops`. Loops that wait for a slot show in `status` as
`waiting for a slot`.

## Risks / Trade-offs

- A parked loop whose answer comes while the pool is full waits for a
  slot. The ask is not lost (D3). The answer just starts later.
- A slot returned at a park may come back to the same loop cold, when
  another lock key was prepared there meanwhile. The warm seed limits
  this (`coding-loop/FR-446`).
- `start-loop-worktrees-from-a-warm-build` defines `coding-loop/FR-449`.
  This change depends on it, so it lands and archives after it.

## Migration

On deploy, `Gc` returns the slots of loops that parked before the
change (D2). No data moves. The kept refs and branches are already
there.
