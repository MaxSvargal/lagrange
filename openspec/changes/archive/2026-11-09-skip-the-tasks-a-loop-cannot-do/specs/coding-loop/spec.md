## ADDED Requirements

### Requirement: `coding-loop/FR-235` - the loop skips the tasks it cannot do

The task picker SHALL start no run for an open task whose text marks it
attended (`{person: ...}` or `(attended`), nor for one that names a change as
a precondition with `lands` or `has landed` while that change is still under
`openspec/changes/`. The loop SHALL record a `skipped` event with the reason
for each, go on to the next task, and `mix lagrange.loop status` SHALL list
each skipped task once with its reason. A change with a skipped task SHALL end
`waiting`, SHALL NOT be finished or landed, and SHALL hold its dependents.

#### Scenario: an attended task is skipped {#coding-loop/FR-235/S1}
- **GIVEN** tasks 1.1 `(attended, {person: machine})` and 1.2 plain
- **WHEN** the loop runs the change
- **THEN** only 1.2 gets a run, a `skipped` event names 1.1 as attended, status lists it, and the loop ends `waiting`

#### Scenario: a task after an unlanded change is skipped {#coding-loop/FR-235/S2}
- **GIVEN** task 1.1 "After `x` lands, ..." and `openspec/changes/x` exists
- **WHEN** the loop picks tasks
- **THEN** 1.1 is skipped with reason "waits for x to land"; once `x` is archived 1.1 is picked

#### Scenario: all tasks skipped ends waiting {#coding-loop/FR-235/S3}
- **GIVEN** a change whose every open task is attended
- **WHEN** the loop runs it
- **THEN** no run starts, no finish gate runs, and the outcome is `waiting`
