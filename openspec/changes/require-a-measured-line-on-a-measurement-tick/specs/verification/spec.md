## ADDED Requirements

### Requirement: `verification/FR-1578` - ticking a measurement task needs a MEASURED line in the same commit

A commit that ticks a task line holding `{no-behavior: measurement}` SHALL also add a line beginning `MEASURED` followed by a date and a figure, in `docs/agents/measurements.md` or in the Evidence section of the change's `design.md`. A commit that ticks a task whose text says it records a figure in the design SHALL also change that `design.md`. The `task_ledger` step SHALL fail a tick without them, naming the task.

#### Scenario: a bare tick fails {#verification/FR-1578/S1}
- **GIVEN** a commit that ticks `2.4 {no-behavior: measurement}` and adds no `MEASURED` line
- **WHEN** the `task_ledger` step runs
- **THEN** it fails naming task 2.4

#### Scenario: a tick with its figure passes {#verification/FR-1578/S2}
- **GIVEN** the same tick and a `MEASURED 2026-11-27 p90 of 12 runs 410 s` line added to `docs/agents/measurements.md`
- **WHEN** the step runs
- **THEN** it passes

#### Scenario: an old tick is not judged {#verification/FR-1578/S3}
- **GIVEN** a measurement task ticked in an earlier commit with no record and a new commit that edits another task
- **WHEN** the step runs
- **THEN** it does not name the old task
