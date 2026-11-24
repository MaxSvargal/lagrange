## ADDED Requirements

### Requirement: `coding-loop/FR-835` - a slot is returned only by the loop its owner file names

`Gc.return_slot/3` SHALL take the loop it returns the slot for, and SHALL return the slot (detach it at the base, discard its changes, remove its owner file) only while `Slot.owner/1` of the slot names that loop. When the owner file names another loop, or none, it SHALL change nothing in the slot and SHALL record a `slot_return_refused` event with the slot, the loop that asked and the owner it found. The two callers, the end of a loop (`release_slot/1`) and the end of an answered turn (the return after `answered/4`), SHALL both pass their loop; the sweep of `Gc.apply/3` SHALL pass the owner it planned the return for, so a slot that changed hands between the plan and the return is left alone.

#### Scenario: an answered turn does not return a slot that changed hands {#coding-loop/FR-835/S1}
- **GIVEN** an answered turn of loop A that took slot 1, and loop B holding slot 1 afterwards (its owner file names B, its worktree holds one uncommitted file)
- **WHEN** A's turn ends and the runner returns its slot
- **THEN** slot 1 is still on B's branch with the uncommitted file, its owner file still names B, and a `slot_return_refused` event names slot 1, loop A and owner B

#### Scenario: a sweep does not return a slot taken after its plan {#coding-loop/FR-835/S2}
- **GIVEN** a `Gc.plan/3` that lists slot 1 as returnable for loop A, and slot 1 taken by loop B before `Gc.apply/3` runs
- **WHEN** `Gc.apply/3` runs
- **THEN** slot 1 still belongs to B and nothing in it changed

### Requirement: `coding-loop/FR-836` - a slot is held while the process that took it lives

`Slot.take/2` SHALL write, beside the owner file, a hold file `<slot>.hold` holding the taker's OS pid and its start time, and the taker SHALL keep it until the slot is returned. `Gc.plan/3` SHALL NOT list a slot for return while its hold file names a live process, whatever the store says of the owner loop's outcome or runs; once the process is gone, the plan decides by the store as before (`coding-loop/FR-587`, `coding-loop/FR-449`). An answer SHALL take its slot with the hold of the process that runs the answer, so the slot is held from the take, not from the moment the run is marked `running`.

#### Scenario: gc leaves the slot an answer took before it resumed the run {#coding-loop/FR-836/S1}
- **GIVEN** a loop with outcome `refused` and a parked run `waiting`, an answer that has taken slot 1 and has not yet resumed the run, and a `Gc.plan/3` run by the watch in that window
- **WHEN** the plan is made and applied
- **THEN** slot 1 is not listed, its owner file still names the loop and the answer's turn runs in it

#### Scenario: gc returns the slot once its taker is gone {#coding-loop/FR-836/S2}
- **GIVEN** the slot of S1 whose hold file names a process that has exited, and the loop still `refused`
- **WHEN** `Gc.plan/3` runs
- **THEN** the slot is listed for return and `Gc.apply/3` returns it as `coding-loop/FR-587` says

### Requirement: `coding-loop/FR-837` - a slot's liveness is read from its hold file, never from the cwd of a process of another account

`Slot.live?/1` SHALL say whether a slot is held by a live taker from its hold file alone: the recorded pid exists (found by `ps -p`, which sees every account's processes) and its start time equals the recorded one, so a recycled pid does not count. It SHALL NOT read `/proc/<pid>/cwd` or run `lsof` for the turn's own process, which the loop's account cannot read when the turn runs as another account through `lagrange-as`. Every check of whether a slot is in use by a turn (the process check of `coding-loop/FR-746`, the plan of `Gc.plan/3`) SHALL use `Slot.live?/1`.

#### Scenario: a taker of another account counts as live {#coding-loop/FR-837/S1}
- **GIVEN** a hold file naming a live process of another account (pid 1 stands in when the test runs as a non-root user) and a slot whose cwd that process cannot be read from
- **WHEN** `Slot.live?/1` runs
- **THEN** it returns true

#### Scenario: a recycled pid does not hold a slot {#coding-loop/FR-837/S2}
- **GIVEN** a hold file naming a live pid with a start time that differs from the recorded one
- **WHEN** `Slot.live?/1` runs
- **THEN** it returns false and the slot may be returned
