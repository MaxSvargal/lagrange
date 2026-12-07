## Why

On 2026-11-19 the dev1 loop host coded on almost nothing for hours. 12
Lagrange loop units and 2 RESHER ones were "running", but each was a loop
row with no worktree, sleeping in `Lagrange.Loop.Slot.wait/3`. Every slot
of both pools was held by a loop that had parked on an ask, some of them
since the day before. The watch counted the 12 sleeping rows against the
machine's limit of 6 loops, so it started nothing, and dozens of startable
changes waited on "the machine's limit of 6 loops at once". No line in
any unit's journal said why, because `Slot.wait` prints nothing unless a
`:waiting` callback is given, and the runner gives none.

The code that does this:

- `packages/lagrange_loop/lib/lagrange/loop/slot.ex:96-106`: `wait/3`
  calls `:waiting` once, if given, and retries with no bound.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:323-327`:
  `release_slot/2` keeps the slot of a `waiting` or `stalled` loop and
  of one `Gc.parked?/2` names.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2663`:
  `restore_worktree/5` reuses the recorded worktree path.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex:505-506`: `room/1`
  subtracts every live loop, slot waiters included.

MEASURED 2026-11-19 on dev1 (16 cores, 32 GB; slot owner files under
`~/loops/_loop/slots/`, loop rows in `lagrange_loop_dev1`, unit journals):

- Lagrange pool: 4 of 4 slots held by parked loops (4d181668, 63aafe11,
  5f2c4230, e767405d). Their oldest park was 30 hours old.
- RESHER pool: 4 of 4 slots held by 2 refused loops with parked runs and
  2 waiting loops.
- 12 Lagrange and 2 RESHER loop rows were live with `worktree` nil,
  queued in `Slot.wait` since 04:29 to 12:14. Their units' journals ended
  at `==> muontrap`.
- Load was 8 to 15 on 16 cores before the operator raised the pool from 4
  to 10 slots by hand and restarted the units. After that, 6 loops took
  slots within 4 minutes.

Read by lane loopanalysis-1202 on 2026-12-02 from `lagrange_loop_dev1`
(`events`, `items`) and the watch journals, last 7 days, pool of 12
slots. Not a timed measurement:

- The Lagrange watch tick on base 195ca936 refused 118 startable
  changes with "no free slot ... 0 held by parked loops, 12 by running
  loops": the parked clause holds, but a running loop whose run only
  waits or spins still holds its slot. Two RESHER loops (runs c4acb518
  and 7436d21f) held slots from 2026-12-01 15:13Z to 2026-12-02 05:55Z
  while their runs answered the same base conflict about 490 times each
  with empty turns.
- `mix lagrange.loop status`: 69 answers wait for a delivery slot.
  93 `answer_slot_timeout` events on 31 runs from 2026-12-01 to
  2026-12-02 ("answer: no free slot ... in 30 minutes",
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex:4516`).
- Asks classed merge or slot: Lagrange 48 asks on 38 runs held 2085
  run-hours, 29 still open; RESHER 11 runs held 177 run-hours.

## What Changes

- **A slot wait says who holds the pool and ends at a deadline**
  (`coding-loop/FR-586`). A loop that finds its pool full records and
  prints the holders: each holder's loop, change, outcome and the run
  and ask that keep it. It says so again when the holders change. After
  `loop: [slot_wait_minutes:]` (default 30) it ends `stalled` and takes
  no worktree. The stall's cause is recorded as not the task's own, so
  the change starts again when a slot frees, with no person.
- **A parked loop gives its slot back, and an answer takes one**
  (`coding-loop/FR-587`). When a loop parks or ends with a `waiting` or
  `stalled` run in a slot, the runner first keeps the slot's uncommitted
  changes under the run's kept ref, then returns the slot. An answer, or
  the watch delivering a decision, takes a slot of the pool, waiting as
  FR-586 says. It switches the slot to the run's branch or kept ref, as
  `coding-loop/FR-375` restores a missing worktree, and never runs in a
  slot another loop holds. This changes the parked clauses of
  `coding-loop/FR-374` and `coding-loop/FR-449`.
- **The watch counts loops that hold a slot and starts none into a full
  pool** (`coding-loop/FR-588`). Toward the machine's limit it counts only
  live loops that hold a worktree. A live loop that waits for a slot is
  listed as waiting for one, beside the limit. While the pool has no free
  slot, the watch starts no code loop, and the change waits with a reason
  that names the pool's holders.

### Already covered (cited, not re-specified)

| Point | Covered by | State |
| --- | --- | --- |
| A loop whose outcome is `waiting` with no parked run keeps its slot (4d181668) | `coding-loop/FR-510` in `free-finished-loops-and-report-gc-truthfully` | approved |
| A parked run nobody answers stays forever | `coding-loop/FR-503` to `FR-506` in `end-and-repair-parked-runs` (withdraw, expiry) | approved |
| An answer started by hand is not counted | `coding-loop/FR-553` in `count-every-run-unit-against-the-turns-limit` | approved |
| The answer is delivered by the watch | `coding-loop/FR-462` in `hand-an-answer-back-to-the-watch` | approved |

## Non-Goals

- The pool's size. It stays the host profile's `slots`. The dev1 value
  is set in the host repository.
- Withdrawing or expiring parked runs (`end-and-repair-parked-runs`).
- The gate seat and the heavy-run queue.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-586` to `coding-loop/FR-588`, and
  modifies `coding-loop/FR-449`.
- `loop-resources`: modifies `coding-loop/FR-374`.

## Impact

- `packages/lagrange_loop` (app `lagrange_loop`):
  - `Lagrange.Loop.Slot` (`wait/3` with holders and a deadline)
  - `Lagrange.Loop.Worktree` (`slotted`)
  - `Lagrange.Loop.Runner`: the slot taken before the row counts,
    `release_slot`, and `restore_worktree` taking a slot
  - `Lagrange.Loop.Gc` (return a parked loop's slot)
  - `Lagrange.Loop.Watch`: `live/1`, `room/1` and the start reason
- No resource change.

## Metric

- Idle slot-minutes while a startable change waits and a slot is held by
  a parked loop: about 4 slots x 8 hours on 2026-11-19; target 0.
- Live loop rows with no worktree counted toward the limit: 12; target 0.
