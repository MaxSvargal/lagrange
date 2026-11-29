## Context

A seat is a lock directory `lane-gate-REPO-N.lock` (`seat_lock`), a clone
(`seat_clone`) and a unit name `lagrange-lane-gate-REPO-N` (`seat_unit`) in
`lagrange-lane-gate`. The holder entry starts the unit with
`systemd-run --unit=... --pipe --wait`; a prepush or step runs inside
`mix gatehouse.heavy`, whose ticket in the heavy queue records the `cwd` the
run works in, here the seat's clone. The entry already ends a run cleanly on
SIGTERM: its trap stops the unit, restores the clone, writes `exit`, and
`cleanup` releases the lock (`free_holder`, deployment/FR-446). A detached run
is its own entry in a unit `lagrange-lane-gate-REPO-run-ID`.

## Decisions

### D1. Cancel reuses the holder's own end

`cancel seat N` reads the seat's lock. With a live holder it sends SIGTERM and
waits up to `LANE_GATE_GRACE_S`, as `free_holder` does, after the entry has
recorded the cancel line. `cancel ID` maps a running detached run to the seat
it holds through the run directory and does the same. One end path means the
clone restore and the lock removal are not written twice.

### D2. The heavy run is found by the seat's clone

After the holder ends, `cancel` lists the heavy queue of the repository
(`mix gatehouse.heavy status`, read in the first clone as the `heavy` subcommand
does) and runs `mix gatehouse.heavy cancel ID --note "lane-gate cancel"` for each
ticket whose `cwd` is the seat's clone and whose state is not finished. A
ticket is not matched by command line, so another seat's run is never touched.

### D3. A loaded unit with no holder is cleared before the start

Before `systemd-run`, the claim asks `systemctl --user show -p LoadState` of
the seat's unit. If the unit is loaded and the seat's lock names no live
holder, the claim runs `stop` and `reset-failed`, then polls up to 10 s for
`LoadState=not-found`. If it is still loaded it refuses with a line naming the
unit and exit 75 instead of letting systemd say "Unit already loaded".

### D4. Nothing to cancel is not an error

A seat with no lock, an unknown id, or a run that has ended exits 0 and prints
`lane-gate: nothing to cancel on seat N of REPO`, so a retry loop is safe. A
cancel of a queued id is passed to the `deployment/FR-534` path unchanged.

## Reuse record

- `free_holder`, `reclaim`, `seat_unit`, `seat_lock` in `lagrange-lane-gate`:
  reused as they are; `cancel` calls them.
- `Gatehouse.HeavyRun.Queue.cancel/2` through `mix gatehouse.heavy cancel`:
  reused for the heavy run; no new queue code.
- `deployment/FR-534` `cancel ID` of the approved queue change: cited for the
  queued case; this change adds the running and seat-addressed cases and does
  not redefine the id grammar.
- Considered and rejected: a new `gatehouse` task. The seat, its unit and its
  clone exist only in the host script.

## Enforcement mechanism

The tests of `loop_host_lane_gate_cancel_test.exs` run the entry with stub
`systemctl` and stub `mix gatehouse.heavy` binaries that record their calls and
keep a unit state file. The claim's clearing is enforced by the entry itself:
it never reaches `systemd-run` with a loaded unit and no holder.

## Risks / Trade-offs

- A cancel races the run's own end. Both go through the one trap and the lock
  directory, so the later one finds no lock and exits 0 (D4).
- A heavy ticket whose `cwd` was reused by another run of the same seat: the
  ticket's state and pid are checked, and only a ticket whose process is gone
  or which belongs to the ended holder is cancelled.

## Open Questions

- None blocking. Whether `cancel` should also accept a repository's whole set
  of seats (`cancel all`) is left to a later change.
