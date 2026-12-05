## ADDED Requirements

### Requirement: `testing/FR-2045` - a file's pass is recorded once the file is done, not when the suite ends

While a run goes on, the recorder SHALL record a test file's pass once
every module the file defines is loaded, every test module of it has
finished, at least one of its tests passed and none failed, at the latest a
few seconds after its last module finished. A run that is stopped, killed or
ends red afterwards SHALL keep the passes it recorded. A file whose key had
no pass before the run, recorded by it and failing afterwards, SHALL lose
the pass and SHALL NOT be reported as a closure miss; a file whose key had
a pass before the run and fails SHALL still be a closure miss
(`testing/FR-004`). A file a module of which has not been loaded yet SHALL
NOT be recorded before the suite ends.

#### Scenario: a passed file is kept when the run stops {#testing/FR-2045/S1}
- **GIVEN** a run whose file's only module passed and finished
- **WHEN** a second passes and the run is then stopped
- **THEN** the file's key has a recorded pass

#### Scenario: a later failure undoes the run's own pass only {#testing/FR-2045/S2}
- **GIVEN** a file recorded during the run, and another whose key passed before the run
- **WHEN** a test of each fails afterwards and the suite ends
- **THEN** the first loses its pass and is no closure miss; the second is a closure miss

#### Scenario: a file still compiling waits {#testing/FR-2045/S3}
- **GIVEN** a file defining two modules, the first finished and the second not loaded
- **WHEN** two seconds pass
- **THEN** no pass is recorded for the file

## MODIFIED Requirements

### Requirement: `testing/FR-003` — a pass is recorded under the closure's content

A test file's key SHALL be a hash over the sorted paths and contents of
its closure. When a test file passes with no failure, its key SHALL be
recorded in a store under the repository's git common directory, shared
by every worktree. A `machine_global` file SHALL be recorded the same way.
A failure and a skip of the whole file SHALL NOT be recorded as a pass;
an interrupted run SHALL record only the files it finished
(`testing/FR-2045`). A file every test of which the run excluded or skipped
SHALL be recorded as a skip instead. `mix test.affected` with no `--since`
SHALL run every test file whose key has neither a recorded pass nor a
recorded skip. `mix prepush`'s suite step SHALL run that selection.

#### Scenario: a recorded pass is not rerun {#testing/FR-003/S1}
- **WHEN** a test file passed and nothing in its closure changed since
- **THEN** `mix test.affected` does not select it

#### Scenario: a change outside the closure keeps the pass {#testing/FR-003/S2}
- **WHEN** a test file passed and a file outside its closure changed
- **THEN** its key is unchanged and it is not selected

#### Scenario: a failure is never recorded {#testing/FR-003/S3}
- **WHEN** a test file fails
- **THEN** no pass is recorded under its key and it is selected again

#### Scenario: another worktree's pass counts {#testing/FR-003/S4}
- **WHEN** a test file passed in one worktree and a second worktree holds the same closure contents
- **THEN** the second worktree does not select it

#### Scenario: a machine-global pass is not rerun {#testing/FR-003/S5}
- **WHEN** a `machine_global` test file passed and nothing in its closure changed since
- **THEN** `mix test.affected` does not select it
