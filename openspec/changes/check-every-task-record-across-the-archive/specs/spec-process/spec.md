## ADDED Requirements

### Requirement: `verification/FR-1398` - every task record is checked across the archive on demand

`mix gatehouse.openspec.records` SHALL read every `tasks.md` under
`openspec/changes/`, archived changes included, and for each note of a
ticked task that starts with a line of `openspec: [tick_requires:]` SHALL
check that the note's path exists in the working tree. A missing path under
`openspec/changes/<id>/` SHALL be looked up under
`openspec/changes/archive/*-<id>/`. A path listed in the file named by
`openspec: [removed_files:]` SHALL pass. Each dead record SHALL print one
line naming the `tasks.md`, its line, the label and the path, and the task
SHALL exit 1 when any record is dead and 0 otherwise. No commit gate SHALL
run it.

#### Scenario: a deleted test is reported {#verification/FR-1398/S1}
- **GIVEN** an archived change whose ticked task notes `Caught-by: test/a_test.exs:3 -- "x"`, and no `test/a_test.exs`
- **WHEN** `mix gatehouse.openspec.records` runs
- **THEN** it prints the archived `tasks.md`, the note's line, `Caught-by` and `test/a_test.exs`, and exits 1

#### Scenario: an archived change path and a removed file pass {#verification/FR-1398/S2}
- **GIVEN** one note naming `openspec/changes/c/contract/x_test.exs` with the file under `archive/2026-11-01-c/`, and one naming a deleted file listed in the `removed_files:` file
- **WHEN** the task runs
- **THEN** it prints nothing and exits 0
