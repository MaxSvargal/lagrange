## ADDED Requirements

### Requirement: `coding-loop/FR-2244` - a take of a branch a slot has checked out takes that slot or waits for it

When a take of a slot (`coding-loop/FR-447`) is for a branch that a slot of the same pool has checked out, `Lagrange.Loop.Slot.take/3` SHALL consider that slot only, under the pool's take lock: it SHALL take it when it is free or when the take's reclaim returns it (`coding-loop/FR-1505`, `coding-loop/FR-2245`), and SHALL otherwise count the pool as full, so the taker waits in the admission queue as for a full pool and its wait ends as that wait ends (`coding-loop/FR-587`). A take SHALL NOT switch another slot to that branch, which git refuses. A branch held by a worktree outside the pool SHALL leave the take as it was.

#### Scenario: a free slot that still has the branch is taken {#coding-loop/FR-2244/S1}
- **GIVEN** a pool of 2 slots, slot 1 free and detached, slot 2 free (no owner file) with the branch `loop/c/88cd395f` still checked out
- **WHEN** a loop takes a slot on that branch
- **THEN** it takes slot 2, which is on the branch with the loop as its owner, and slot 1 stays free

#### Scenario: a live holder of the branch makes the take wait, not fail {#coding-loop/FR-2244/S2}
- **GIVEN** the same pool, slot 2 on the branch and held by a live loop, slot 1 free
- **WHEN** another loop takes a slot on that branch with a wait of 60 s
- **THEN** the take ends `{:error, :slot_timeout}` with slot 2 unchanged and slot 1 free, and a take whose holder returns slot 2 while it waits takes a slot on the branch

### Requirement: `coding-loop/FR-2245` - a take never reclaims a slot whose taker lives

The reclaim of a take (`coding-loop/FR-1505`) and the holders the waiting line names SHALL use one predicate, `Lagrange.Loop.Gc.reclaimable?/2`: a slot is returned to the pool by a take only when its hold file names no live process (`Lagrange.Loop.Slot.live?/1`, `coding-loop/FR-836`) and its owner loop holds it no more. A take SHALL NOT return, switch, or stop a process inside, a slot whose taker's process lives, whatever the store says of the owner loop's outcome.

#### Scenario: the slot of an ended loop whose agent still runs in it is left alone {#coding-loop/FR-2245/S1}
- **GIVEN** a pool of 1 slot whose owner loop has the outcome `failed`, and whose hold file names a live process whose working directory is the slot
- **WHEN** a new loop takes a slot with a wait of 1 minute
- **THEN** no `slot_reclaimed` event is recorded, the slot keeps its owner and branch, and the process still runs
