## Why

`mix lagrange.loop answer` runs a parked run's turn in the slot its loop
recorded whenever that slot's owner file names the loop
(`coding-loop/FR-587`). The owner file names a loop, not a run. While one
run of a loop is answered in the slot, an answer to a second run of the
same loop takes the same slot and switches it to its own branch under
the first run's turn. On 2026-11-20 the answers to three runs of RESHER
change 193 failed on a dirty slot that held loop da8e0e04's uncommitted
102-file diff (orchestrator decision log), and an orchestrator had to
stash that diff by hand on dev1 before the answers could run.

The code that does this:

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:3254-3259`,
  `restore_worktree/4`: the recorded slot is reused when
  `Slot.owner(path) == loop.id`, with no look at the loop's other runs.

Reproduced in `packages/lagrange_loop/test/lagrange/loop/answer_slot_owner_test.exs`:
an answer to a second run of the loop, given during the first run's
answer turn, ran in the first run's slot, switched it to its own branch
and overwrote the first run's uncommitted file.

## What Changes

- **An answer runs in its loop's recorded slot only while no other run
  of the loop holds it** (`coding-loop/FR-668`). When another run of the
  loop is `running`, whether the loop itself or another answer, the
  answer takes a free slot of the pool by the rule a loop's start uses
  (`Slot.wait/3`, `coding-loop/FR-586`), writes the loop as the slot's
  owner and the slot's path on the loop, and leaves the held slot as it
  is. With no free slot it refuses with the line of
  `coding-loop/FR-587/S3` once the wait ends, the run still `waiting`
  and its answer kept.

### Already covered (cited, not re-specified)

| Point | Covered by | State |
| --- | --- | --- |
| An answer never runs in a slot another loop owns | `coding-loop/FR-587/S2` in `free-the-slots-parked-loops-hold` | approved |
| An answer into a full pool waits out `slot_wait_minutes` and keeps the answer | `coding-loop/FR-587/S3` in `free-the-slots-parked-loops-hold` | approved |
| The watch delivers a kept answer once a slot is free | `coding-loop/FR-462` in `hand-an-answer-back-to-the-watch` | approved |

## Non-Goals

- The owner file's format. It still names a loop; the runs of a loop are
  told apart by their state in the loop's database.
- A plain worktree (no pool) shared by two runs of one loop.
- The pool's size.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-668`.

## Impact

- `packages/lagrange_loop` (app `lagrange_loop`):
  - `Lagrange.Loop.Runner`: `restore_worktree/4` and its new
    `answer_holds?/3`
- No resource change.

## Metric

- Answers that ran in a slot another run of their loop held: 3 on
  2026-11-20 (RESHER change 193); target 0.
