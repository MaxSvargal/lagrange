## Decisions

- **D1. The commit calls the check's rule.** `retry_fault/6` is taken out of `retry_check/8` and both callers use it, so the bound, the event and the refetch have one definition.
- **D2. A live loop's park resumes by an answer.** The watch cannot restart a change whose loop lives, so it records `resume` through `Decide.decide/4`, and the delivery path that carries a person's answer carries it.
- **D3. Room is counted once.** `Watch.slots/2` subtracts the starts that still wait; loops, answers and repairs of main ask that one count.
- **D4. The inbox waits for the spent tries.** A `harness` park keeps its row in the ask stream and in `status`; the item is `machine:CAUSE`, which `coding-loop/FR-10465` already keeps.

## Risks / Trade-offs

- [A host with no watch shows a `harness` park in `status` only] -> such a host has no retry either; `status` names the run.
- [A waiting repair of main holds the next free slot] -> one session runs at a time, so it holds one slot at most.

## Forward review

### Related changes

- Builds on `settle-mechanical-stops-before-an-ask` (`coding-loop/FR-1943`), `retry-machine-faults-without-a-person` (`coding-loop/FR-10465`) and `free-the-slots-parked-loops-hold` (`coding-loop/FR-587`, `coding-loop/FR-588`).

### Options

Two-way door: no stored shape changes, so a revert restores the old behaviour. More slots and a new setting were ruled out by the owner.

### Load and time budget

A fault at the commit costs at most two more gate runs. The watch's tick reads the waiting runs once more and counts the tries of each `harness` run.

### Complexity

O(waiting `harness` runs) queries a tick; the slot count is O(live loops).

### Resource bounds

Two retries a commit, `machine_retries` resumes a task, one delivery of a loop at a time.

### Recursion and re-entry

`committed/5` calls itself at most twice. A decided run is skipped by the next tick, so one backoff gives one answer.

### Failure and degraded mode

Spent retries park with one named cause; spent resumes open one orchestrator item.

### Security and tenancy

n/a: runner state of one repository.

### Public interface

`Lagrange.Loop.Watch.slots/2` with a `waiting` count, `MachineParks.resume/3`, `MachineParks.spent/3` and `MainRepair.waits?/1`; the earlier arities stay.

### Observability

`harness_retry` events name the try and the environment; the wait reason names the waiting starts; an answer by the watch reads `rule:machine`.

### Second and third step

A product needs no change. The same count of room can serve any later kind of start.
