## ADDED Requirements

### Requirement: `coding-loop/FR-586` - a loop that waits for a slot names the holders and stops at a deadline

A loop that finds its pool full SHALL record a `slot_wait` run event and
SHALL print one line naming the pool, its size and each holder: the
holder's loop id, change and outcome, and, when a parked run keeps it,
that run and the first line of its ask. It SHALL record and print again
only when the set of holders changes. When no slot is free after
`loop: [slot_wait_minutes:]` (default 30), the loop SHALL end `stalled`
with a `slot_timeout` event, SHALL take no worktree, and SHALL record
the stall's cause as not the task's own (`coding-loop/FR-442`), so the
watch starts the change again once a slot is free. A run whose change is
not on the base yet, a repair started from its own branch, SHALL wait with
no deadline, since the watch cannot start it again.

#### Scenario: a full pool is named {#coding-loop/FR-586/S1}
- **GIVEN** a pool of 2 slots, one held by a loop with a `waiting` run and one by a running loop
- **WHEN** a third loop starts on the pool
- **THEN** one `slot_wait` event and one printed line name both holders, the waiting run and the first line of its ask, and no second line is printed while the holders stay the same

#### Scenario: the wait ends at the deadline {#coding-loop/FR-586/S2}
- **GIVEN** the full pool of S1 and `slot_wait_minutes` of 1 with a stubbed clock
- **WHEN** a minute passes with no slot free
- **THEN** the loop ends `stalled` with a `slot_timeout` event, its row has no worktree, its cause is recorded as not the task's own, and the watch starts the change on the next tick after a slot is free

#### Scenario: a repair waits past the deadline {#coding-loop/FR-586/S3}
- **GIVEN** the full pool of S1, `slot_wait_minutes` of 1 and a run started from `repair/r`, whose change is not on the base
- **WHEN** five minutes pass and a slot becomes free
- **THEN** the run takes the slot and works its first task, and no `slot_timeout` event is recorded

### Requirement: `coding-loop/FR-587` - a parked loop returns its slot and an answer takes one

When a loop ends, parks or is collected by `Gc` with a `waiting` or
`stalled` task run in a slot of a pool, it SHALL first keep the slot's
uncommitted changes under the run's kept ref, and SHALL then return the
slot, detached at the base with its owner removed, recording a
`slot_returned` event that names the run and the ref. Its branches and
kept refs SHALL remain. When `mix lagrange.loop answer` or the watch's
delivery of a decision (`coding-loop/FR-462`) resumes a run whose loop
holds no slot, it SHALL take a slot of the pool, waiting as
`coding-loop/FR-586` states, SHALL switch it to the run's branch, else a
branch of that name at the parent of the kept ref, else the base, in the
order of `coding-loop/FR-375`, SHALL put the kept diff back, and SHALL
record the slot's path on the loop and in a `worktree_restored` event.
An answer SHALL NOT run in a slot whose owner is another loop. When the
wait for a slot ends at its deadline, the run SHALL stay `waiting` with
its answer kept for the watch to deliver.

#### Scenario: a park returns the slot {#coding-loop/FR-587/S1}
- **GIVEN** a loop in a slot whose task run parks `waiting` with one uncommitted file
- **WHEN** the loop ends
- **THEN** the kept ref holds the file, the slot is free and detached at the base, the run's branch remains and a `slot_returned` event names the run and the ref

#### Scenario: an answer takes another slot {#coding-loop/FR-587/S2}
- **GIVEN** the run of S1 whose old slot another loop now holds and a second free slot
- **WHEN** a person runs `mix lagrange.loop answer` on it
- **THEN** the answer's turn runs in the free slot on the run's branch with the kept file restored, the loop records the new path, and the other loop's slot is unchanged

#### Scenario: an answer into a full pool waits {#coding-loop/FR-587/S3}
- **GIVEN** the run of S1 and a pool with no free slot, with `slot_wait_minutes` of 1 and a stubbed clock
- **WHEN** an answer is given and a minute passes
- **THEN** no turn runs, the run is `waiting` with the answer kept, and the watch delivers it once a slot is free

### Requirement: `coding-loop/FR-588` - the watch counts loops that hold a slot and starts none into a full pool

Toward the machine's limit of loops the watch SHALL count only live
loops that hold a worktree: a plain worktree, or a slot whose owner names
the loop. It SHALL list live loops waiting for a slot apart, as `waiting
for a slot`, in `status` and in its decision. For a repository whose
profile gives a pool, the watch SHALL start no code loop while the pool
has no free slot, and each startable change SHALL wait with the reason
`no free slot of <pool>: <n> held by parked loops (<ids>), <m> by
running loops`.

#### Scenario: slot waiters do not fill the limit {#coding-loop/FR-588/S1}
- **GIVEN** a machine limit of 2, one live loop holding a slot, one live loop waiting for a slot and a free slot
- **WHEN** the watch ticks with a startable change
- **THEN** the change starts and the waiting loop is listed as `waiting for a slot`

#### Scenario: a full pool starts nothing {#coding-loop/FR-588/S2}
- **GIVEN** a pool of 2 slots held by one parked loop and one running loop, and room under the machine limit
- **WHEN** the watch ticks with a startable change
- **THEN** nothing starts and the change waits with `no free slot of` the pool, `1 held by parked loops` with the parked loop's id and `1 by running loops`

### Requirement: `coding-loop/FR-449` - finished loops free their slot and worktree, parked runs keep their work

`Gc` SHALL return the slot of a loop that has ended and SHALL remove a
worktree that no task run names. A loop with a `waiting` or `stalled` task
run SHALL keep a plain worktree (`coding-loop/FR-374`); in a slot it SHALL
keep its work under the run's kept ref and its branches and SHALL return
the slot (`coding-loop/FR-587`). The watch SHALL report a slot held longer
than the loop's maximum age. `gc --dry-run` SHALL list what it would
return or remove.

#### Scenario: an ended loop frees its slot {#coding-loop/FR-449/S1}
- **GIVEN** a slot held by an ended loop with no waiting run
- **WHEN** `Gc` runs
- **THEN** the slot is free and detached at the base

#### Scenario: a parked run's slot goes back and its work stays {#coding-loop/FR-449/S2}
- **GIVEN** an ended loop with a `waiting` run in a slot with uncommitted changes
- **WHEN** `Gc` runs
- **THEN** the run's kept ref holds the changes, its branch remains, the run is still `waiting`, and the slot is free and detached at the base

## REMOVED Requirements

### Requirement: `coding-loop/FR-449` - finished loops free their slot and worktree, parked runs keep theirs

**Reason**: a parked run no longer keeps its slot; the requirement is added again above under its new title, with the same id.

**Migration**: none; the parked run's work stays under its kept ref and its branches (`coding-loop/FR-587`).
