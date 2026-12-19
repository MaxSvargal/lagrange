## ADDED Requirements

### Requirement: `testing/FR-12193` - the task check compiles nothing on a built checkout

`mix gatehouse.openspec.task`, through the alias `Gatehouse.StepAlias` gives a project, SHALL load the build in place with no dependency check and no compile, and run the task; only when the task is not built SHALL it compile the dependencies first, with that output on standard error, as `testing/FR-9166` does for the commit guards.

#### Scenario: a task check on a built checkout compiles nothing {#testing/FR-12193/S1}
- **GIVEN** a project whose build holds `gatehouse_openspec`, and a source file changed since
- **WHEN** `mix gatehouse.openspec.task CHANGE ID` runs
- **THEN** it prints the task, no file of the build changes and no `Compiling` line is written
