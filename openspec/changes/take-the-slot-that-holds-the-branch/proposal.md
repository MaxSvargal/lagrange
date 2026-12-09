## Why

The owner reported on 2026-12-08 that RESHER change 152 failed 43 loop runs in 24 hours on check host 178. The answers to its parked run `88cd395f` were never delivered: each delivery recorded `delivery_failed` with "take a slot of /home/gate/loops/_loop/slots/resher-e2d10ba6 from branch loop/152-derive-screens-from-declarations/88cd395f: fatal: '...' is already used by worktree at '.../slots/resher-e2d10ba6/1'". Runs also ended in bursts with "withdrawn: its loop was superseded" and "harness fault: {:agent_exit, 143, \"[]\"}" (SIGTERM).

Two faults in the slot take, both at `packages/lagrange_loop/lib/lagrange/loop/slot.ex` and `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (base `dcaeb0285`):

- `Slot.take/3` walks the pool from slot 1 and never looks at which slot has the branch checked out, so the answer's take switches some other slot to a branch git already has checked out in slot 1, and git refuses (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:6086`, the `take a slot of` step). Every retry fails the same way.
- The take's reclaim (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:548`) returns a held slot when `Gc.gone_holder?/1` says its loop ended, without the live-taker check that `Gc.plan/3` applies (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:75`, `coding-loop/FR-836`). An answer takes its slot while its run is still `waiting` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:5594` takes, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:5666` resumes) and a superseded loop's run is withdrawn and its loop settled (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:536`) while its process may still work in the slot. A new loop's take then reclaims that slot and `Slot.switch/4` sends TERM to every process inside it (`packages/lagrange_loop/lib/lagrange/loop/slot.ex:308`), which is the agent's exit 143; the watch starts the task again and the next take repeats it. See design.md, Evidence.

## What Changes

- **`coding-loop/FR-2244`: a take of a branch a slot of the pool has checked out takes that slot when free or reclaimable, and otherwise waits as for a full pool.**
- **`coding-loop/FR-2245`: a take reclaims a slot only when no live process holds it, through one predicate shared with the waiting line.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-2244, coding-loop/FR-2245 (added).

## Non-Goals

- No new option or toggle: the slot registry (owner and hold files, `git worktree list`) stays the one source of truth.
- A branch held by a worktree outside the pool is not taken over; the take fails as before.

## Metric

- `delivery_failed` events whose reason holds "is already used by worktree" on host 178: 43 runs of change 152 in the 24 hours to 2026-12-08; target 0 in the 7 days after the deploy.
- `harness fault: {:agent_exit, 143, ...}` ends of a run whose slot a `slot_reclaimed` event named in the same minute: target 0.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/slot.ex`, `worktree.ex`, `gc.ex`, `runner.ex`.
- `packages/lagrange_loop/test/lagrange/loop/slot_branch_holder_test.exs`: the tests of this change.
- `packages/lagrange_loop/test/lagrange/loop/slot_release_test.exs`: its holder's hold file names a gone process, as an ended loop's does.
