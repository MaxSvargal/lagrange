## MODIFIED Requirements

### Requirement: `verification/FR-10633` - the archive moves later tasks to their targets

When every open task of a change is deferred by `{later:}`, the archive of the change SHALL first append each deferred task whose target resolves to that target, without its marker and naming the change and task it came from: under a new numbered group `Moved from CHANGE` of a target change's `tasks.md`, or under a `## Moved from CHANGE` heading of a target file. It SHALL tick the task's line in the archived change with `{no-behavior: moved to TARGET}` in place of the marker. It SHALL copy each file under `person/` a task moved to a change names into that change under its next free number, and the moved task SHALL name the copy. A refused archive SHALL put back every file it wrote. A change with an open task that is not deferred SHALL move nothing.

#### Scenario: the archive moves every later task to its target {#verification/FR-10633/S1}
- **GIVEN** change c17 with task 1.1 ticked, 1.2 deferred to `docs/measurements.md` and 1.3 deferred to change c40, and c40 depending on c17
- **WHEN** c40 is planned and c17 is archived
- **THEN** c40 is startable, c40's `tasks.md` gains group 2 `Moved from c17` with task 2.1 from c17 1.3, the file gains task 1.2 under `## Moved from c17`, and c17's 1.2 and 1.3 are ticked naming their targets

#### Scenario: a change with other open work moves nothing {#verification/FR-10633/S2}
- **GIVEN** change c17 with an open task that is not deferred beside its later tasks
- **WHEN** c17's later tasks would move
- **THEN** nothing moves

#### Scenario: a moved task takes its person file along {#verification/FR-10633/S3}
- **GIVEN** change c17 with a task deferred to c40 that names `person/001-run-it.md`, and c40 with a person file 001 of its own
- **WHEN** c17's later tasks move
- **THEN** c40 holds the action as `person/002-run-it.md`, naming c17 and its task at the end, the moved task names it, and c40's own file and c17's are unchanged
