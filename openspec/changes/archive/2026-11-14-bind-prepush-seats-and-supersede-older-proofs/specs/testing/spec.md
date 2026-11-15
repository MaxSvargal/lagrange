## ADDED Requirements

### Requirement: `testing/FR-1207` - a failed background gate keeps its output and its shadow build is rebuilt

`gate-worker.sh` SHALL write the whole output of each run to `gate.<key>.log` beside its queue files. A failed verdict SHALL name that file in `log`, and a failure with no parsed finding SHALL name it in its finding. After a failed run it SHALL remove the shadow worktree's `_build/`, so the next run clones the checkout's again.

#### Scenario: a failed run leaves a log and no shadow build {#testing/FR-1207/S1}
- **GIVEN** a gate run that prints several lines and fails
- **WHEN** the worker records its verdict
- **THEN** the verdict's `log` names a file holding every line, the finding names the file, and the shadow worktree holds no `_build/`

### Requirement: `testing/FR-1208` - a light process command takes a gate slot of its own

`Gatehouse.GateSlot.alias/2` and `hold/3` SHALL accept `light: true`, which takes one of two slots (the two ports below the gate pool's) that no other kind of command takes, so a light command never queues behind a gate run holding the whole gate pool. The root `mix.exs` SHALL wrap `openspec.check` as light.

#### Scenario: a light command runs while the gate pool is full {#testing/FR-1208/S1}
- **GIVEN** a gate pool of one slot held by a heavy command
- **WHEN** three light commands ask
- **THEN** two run at once and the third prints the wait line naming the two light holders, then runs when one ends
