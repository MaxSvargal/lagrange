## MODIFIED Requirements

### Requirement: `coding-loop/FR-374` - gc and the orphan rule keep a parked run's worktree

`mix lagrange.loop gc` SHALL count a loop as parked when any of its task
runs is in state `waiting` or `stalled`, whatever the loop's outcome,
and SHALL keep that loop's branches and kept refs, listing it as
`parked` with the task run and the first line of its ask. It SHALL keep
a parked loop's plain worktree; a parked loop's slot of a pool SHALL be
returned as `coding-loop/FR-587` states, after its changes are kept. When
the watch finds a loop's owner gone (`orphaned`), it SHALL leave that
loop's `waiting` and `stalled` task runs in their state.

#### Scenario: an orphaned loop with a waiting run {#coding-loop/FR-374/S1}
- **GIVEN** a loop whose outcome is `failed` after an `orphaned` event, one task run of it in state `waiting` with an ask, its plain worktree and its branch
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree and the branch remain, the output lists the loop as parked with the run and the ask's first line, and the task run is still `waiting`

#### Scenario: an ended loop with no parked run {#coding-loop/FR-374/S2}
- **GIVEN** a loop whose outcome is `failed` and whose task runs are all `converged` or `failed`
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** its worktree and its branches are gone

#### Scenario: the orphan rule leaves a waiting run {#coding-loop/FR-374/S3}
- **GIVEN** a running loop whose owner process is gone and whose task runs are one `waiting` and one `running`
- **WHEN** the watch ticks
- **THEN** the loop ends `failed` with an `orphaned` event, the waiting run is still `waiting` with its ask, and the loop's worktree remains

#### Scenario: a parked loop in a slot {#coding-loop/FR-374/S4}
- **GIVEN** a loop whose outcome is `waiting`, one task run of it `waiting` with an ask, in a slot of a pool with one uncommitted file
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the output lists the loop as parked with the run and the ask's first line, the kept ref holds the file, the branch remains, and the slot is free
