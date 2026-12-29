## ADDED Requirements

### Requirement: `verification/FR-10632` - a later tag names where its task goes

The first word of a `{later:}` marker SHALL be its target: the id of an open change, or the path of a file of the repository, relative and inside it; the rest SHALL be its reason. The status check SHALL report an open task whose `{later:}` marker names no target, or names the task's own change.

#### Scenario: a later tag names a change or a file {#verification/FR-10632/S1}
- **GIVEN** open task 1.2 `{later: docs/measurements.md a day of 178}` with that file present, open task 1.3 `{later: c40 needs the live source}` with change c40 open, and in another change open task 1.1 `{later: v3}` and ticked task 1.2 `{later: v3}`
- **WHEN** the status check runs
- **THEN** it reports only task 1.1 `Probe`, whose marker names no open change and no file

### Requirement: `verification/FR-10633` - the archive moves later tasks to their targets

When every open task of a change is deferred by `{later:}`, the archive of the change SHALL first append each deferred task whose target resolves to that target, without its marker and naming the change and task it came from: under a new numbered group `Moved from CHANGE` of a target change's `tasks.md`, or under a `## Moved from CHANGE` heading of a target file. It SHALL tick the task's line in the archived change with `{no-behavior: moved to TARGET}` in place of the marker. A refused archive SHALL put back every file it wrote. A change with an open task that is not deferred SHALL move nothing.

#### Scenario: the archive moves every later task to its target {#verification/FR-10633/S1}
- **GIVEN** change c17 with task 1.1 ticked, 1.2 deferred to `docs/measurements.md` and 1.3 deferred to change c40, and c40 depending on c17
- **WHEN** c40 is planned and c17 is archived
- **THEN** c40 is startable, c40's `tasks.md` gains group 2 `Moved from c17` with task 2.1 from c17 1.3, the file gains task 1.2 under `## Moved from c17`, and c17's 1.2 and 1.3 are ticked naming their targets

#### Scenario: a change with other open work moves nothing {#verification/FR-10633/S2}
- **GIVEN** change c17 with an open task that is not deferred beside its later tasks
- **WHEN** c17's later tasks would move
- **THEN** nothing moves
