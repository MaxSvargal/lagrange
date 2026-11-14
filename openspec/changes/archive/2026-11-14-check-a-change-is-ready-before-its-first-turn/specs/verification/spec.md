## ADDED Requirements

### Requirement: `verification/FR-1178` - an approved change is checked against its base before its first turn

A readiness check SHALL read each open numbered task of a change against
a tree without compiling it or using the network, and SHALL report: a
`mix` task named in the task's Verify text that the tree does not define
(`error`); a task text that waits for a change still under
`openspec/changes/`, or a `depends_on` change not archived (`error`); and
a task without a `{tokens: N}` estimate (`warning`). A Mix task SHALL
count as defined when the tree defines it, when it is a built-in or alias,
or when a task of the same change outside a Verify text names it.
`mix gatehouse.openspec.approve` SHALL print the findings of each change
it approves or would approve and SHALL NOT refuse an approval for one. The
loop SHALL start no model turn for a task with an `error` finding of the
first two kinds, SHALL record a `skipped` event with the reason, and
SHALL go on to the next task.

#### Scenario: a Mix task the tree does not define {#verification/FR-1178/S1}
- **GIVEN** a task whose Verify names `mix gatehouse.flake --load 2` and a tree with no such task
- **WHEN** the check reads the change
- **THEN** it reports an `error` finding for the task naming `gatehouse.flake`

#### Scenario: a defined, built-in, alias or self-created task {#verification/FR-1178/S2}
- **GIVEN** Verify steps naming a task the tree defines, `mix test`, an alias of a `mix.exs`, and a task that an earlier task of the same change adds
- **WHEN** the check reads the change
- **THEN** it reports no finding for any of them

#### Scenario: a task that waits for an open change {#verification/FR-1178/S3}
- **GIVEN** task 1.1 "After `x` lands, ...", `openspec/changes/x` present, and a change that depends on the open change `y`
- **WHEN** the check reads the change
- **THEN** it reports an `error` finding for 1.1 naming `x` and one for the dependency `y`; once `x` is archived the 1.1 finding is gone

#### Scenario: a missing estimate is a warning {#verification/FR-1178/S4}
- **GIVEN** a task with no `{tokens: N}`
- **WHEN** the check reads the change
- **THEN** it reports a `warning` finding for the task and no `error`

#### Scenario: approval prints the findings and still approves {#verification/FR-1178/S5}
- **GIVEN** a draft that validates, with one task naming an undefined Mix task
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** the change is approved and the output holds a line naming the task and the Mix task

#### Scenario: the loop parks the task before a turn {#verification/FR-1178/S6}
- **GIVEN** tasks 1.1 naming an undefined Mix task in its Verify and 1.2 plain
- **WHEN** the loop runs the change
- **THEN** only 1.2 gets a run, a `skipped` event names 1.1 with the Mix task, and the loop ends `waiting`
