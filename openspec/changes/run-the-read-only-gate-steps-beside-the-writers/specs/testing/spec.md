## ADDED Requirements

### Requirement: `testing/FR-1117` - a read-only gate step runs beside the build writers

A `reads` step of `mix precommit` and `mix prepush` SHALL wait for `compile` and the `alone` steps and SHALL NOT wait for a `writes` step. For that to hold, no step other than an `alone` step SHALL change the Mix project or the working directory of the gate's VM, directly or through a Mix task that loads dependencies; a step that must do so SHALL run `mix` as an OS subprocess. The gate SHALL sample both while it runs, outside the `alone` steps, and SHALL fail naming the states it saw when either moves. This replaces the clause of `testing/FR-1116` that makes a `reads` step wait for the `writes` steps.

#### Scenario: a project entered in process is seen by a reader and by the guard {#testing/FR-1117/S1}
- **GIVEN** a process that enters another Mix project in process and a reader of `Mix.Project.config()` and `File.cwd!/0`
- **WHEN** both run with the guard sampling
- **THEN** the reader sees a second project and directory, and the guard returns that state

#### Scenario: an alone step may move the project {#testing/FR-1117/S2}
- **GIVEN** a step run as an `alone` step that enters another Mix project
- **WHEN** the guard stops
- **THEN** it returns no state, and `layers` is classed `alone`
