## ADDED Requirements

### Requirement: `deployment/FR-12273` - the gate's rules and a commit without code are answered in the caller's tree

`lagrange-mix` SHALL run `gatehouse.openspec.gate_export` in the caller's own tree as `deployment/FR-9364` sets for a command that reads only the source tree. It SHALL run `gatehouse.openspec.task_commit` there too while every staged file is a Markdown file or a YAML file under `openspec/`, the repository's hooks choosing the steps. A commit with any other staged file SHALL go to a seat.

#### Scenario: the export of the gate's rules asks no seat {#deployment/FR-12273/S1}
- **GIVEN** every seat of the repository held and a build of the task in the caller's tree
- **WHEN** `gatehouse.openspec.gate_export` runs through the shim
- **THEN** it runs at once in the caller's tree and exits with the task's exit

#### Scenario: a commit of ticks asks no seat, a commit of code does {#deployment/FR-12273/S2}
- **GIVEN** the seats of S1, and a staged `tasks.md` and `.openspec.yaml`
- **WHEN** `gatehouse.openspec.task_commit` runs through the shim, and again with a staged `.ex` file beside them
- **THEN** the first runs at once in the caller's tree, and the second waits for a seat
