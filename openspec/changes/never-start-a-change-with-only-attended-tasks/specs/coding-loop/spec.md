## ADDED Requirements

### Requirement: `coding-loop/FR-554` - the watch starts a change only when the picker would run one of its tasks

The watch SHALL count a change's tasks as the tasks the task picker
would run for it on the base (`coding-loop/FR-235`), not every open task.
A change whose open tasks the picker all skips SHALL NOT be started, and
`mix lagrange.loop status` SHALL list it under `Waiting:` with the number
of skipped tasks by reason, for example `every open task is skipped: 2
attended, 1 unready`. The packing of a line by `line_tasks` SHALL use the
same count.

#### Scenario: a change of attended tasks is not started {#coding-loop/FR-554/S1}
- **GIVEN** approved change 91 whose open tasks 3.1 and 3.2 are marked `{person: person/91-stand.md}` and `(attended`
- **WHEN** the watch ticks three times with room for loops
- **THEN** no loop of 91 starts and `status` lists `91: every open task is skipped: 2 attended` under `Waiting:`

#### Scenario: one task the loop runs starts the change {#coding-loop/FR-554/S2}
- **GIVEN** approved change 92 with an attended open task 3.1 and a plain open task 3.2
- **WHEN** the watch ticks
- **THEN** a loop of 92 starts, and its events hold a `skipped` event for 3.1 and a run of 3.2

#### Scenario: an unready task counts as skipped {#coding-loop/FR-554/S3}
- **GIVEN** approved change 93 whose only open task's Verify names a Mix task the checkout does not define
- **WHEN** the watch ticks
- **THEN** no loop of 93 starts and its `Waiting:` line reads `every open task is skipped: 1 unready`

#### Scenario: the line counts only tasks the loop runs {#coding-loop/FR-554/S4}
- **GIVEN** `line_tasks: 3`, approved change 94 with one plain and four attended open tasks, and approved change 95 with two plain open tasks
- **WHEN** the watch ticks
- **THEN** one line starts that holds both 94 and 95

### Requirement: `coding-loop/FR-555` - a change with only attended open tasks raises one person item

For each approved change whose open tasks are all attended, the watch
SHALL keep one inbox item addressed to the person, keyed by the change,
whose reason names the attended task ids and the `{person: ...}` files
they cite and points at `mix gatehouse.needs_person`. A later tick SHALL
revise that item in place when the list changes and SHALL NOT open a
second one. The item SHALL close once the change has a task the picker
runs, has no open attended task, or is no longer approved. The change's
`Waiting:` line SHALL name the item. A change whose open tasks the picker
skips for any reason other than attended SHALL get no item of this kind.

#### Scenario: one item across ticks {#coding-loop/FR-555/S1}
- **GIVEN** change 91 of FR-554 S1
- **WHEN** the watch ticks three times and `inbox` runs
- **THEN** it lists exactly one person item for 91, naming 3.1, 3.2 and `person/91-stand.md` and `mix gatehouse.needs_person`

#### Scenario: a new attended task revises the item {#coding-loop/FR-555/S2}
- **GIVEN** the item of S1 and an attended task 3.3 added to 91's `tasks.md` on the base
- **WHEN** the watch ticks
- **THEN** the same item's reason names 3.1, 3.2 and 3.3, and no second item exists for 91

#### Scenario: the item closes when the loop has work {#coding-loop/FR-555/S3}
- **GIVEN** the item of S1, and 91's `tasks.md` on the base with 3.1 and 3.2 ticked and a plain open task 3.4
- **WHEN** the watch ticks
- **THEN** the item is closed and a loop of 91 starts

#### Scenario: one item per change {#coding-loop/FR-555/S4}
- **GIVEN** approved changes 91 and 193, each with only attended open tasks, three in all
- **WHEN** the watch ticks and `inbox` runs
- **THEN** it lists two person items, one for each change, and none per task

#### Scenario: an unready change gets no person item {#coding-loop/FR-555/S5}
- **GIVEN** change 93 of FR-554 S3
- **WHEN** the watch ticks
- **THEN** no inbox item names 93
