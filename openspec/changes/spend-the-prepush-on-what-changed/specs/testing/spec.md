## ADDED Requirements

### Requirement: `testing/FR-1289` - packages compile alone skips a package whose inputs passed

`packages compile alone` SHALL record each package it compiled alone as passed in the pass store under the project hash of `testing/FR-1125`, and SHALL skip, printing it as passed on that hash, a package whose hash has a recorded pass. The starter product's install, boot and run SHALL be keyed on the hashes of every kernel package and the starter's template together, and SHALL run when any of them has no pass. A failure or an interrupted run SHALL record no pass, and `mix prepush --all` SHALL compile every package and run the starter.

#### Scenario: one changed package compiles alone {#testing/FR-1289/S1}
- **GIVEN** a pass store holding a pass for every package and the starter, and a lane that edits one file in `packages/lagrange_loop/lib`
- **WHEN** `packages compile alone` runs
- **THEN** `lagrange_loop` and each package that compiles against it run, every other package is printed passed on its hash, and the starter runs

#### Scenario: a test-only change skips every package {#testing/FR-1289/S2}
- **GIVEN** the pass store of S1 and a lane that edits only files under `packages/lagrange_loop/test`
- **WHEN** `packages compile alone` runs
- **THEN** no package compiles and the starter does not run

#### Scenario: a failure records no pass {#testing/FR-1289/S3}
- **GIVEN** a package whose compile alone fails
- **WHEN** the step runs twice on the same tree
- **THEN** the package compiles both times

#### Scenario: `--all` runs everything {#testing/FR-1289/S4}
- **GIVEN** the pass store of S1
- **WHEN** `mix prepush --all` runs the step
- **THEN** every package compiles and the starter runs

### Requirement: `testing/FR-1290` - gettext and openspec.check in a prepush run on what changed

`gettext` SHALL extract and compare the catalogue of each package that has a `priv/gettext` and whose `testing/FR-1125` project hash has no recorded pass, SHALL record a pass for each package that matched, and SHALL print every other package as passed on its hash. A prepush SHALL run `openspec.check` without `--all`, so each of its checks that declares `paths:` is reported passed earlier on its `testing/FR-1186` content key and every check without `paths:` runs. `mix prepush --all` SHALL run every package's extract and every check.

#### Scenario: gettext extracts one package {#testing/FR-1290/S1}
- **GIVEN** a pass store holding a gettext pass for every package, and a lane that edits a `gettext` call in one package
- **WHEN** `gettext` runs in a prepush
- **THEN** that package's catalogue is extracted and compared, and every other package is printed passed on its hash

#### Scenario: an untouched spec tree reuses its checks {#testing/FR-1290/S2}
- **GIVEN** a recorded pass for each `openspec.check` check that declares `paths:`, and a lane that edits no file those globs match
- **WHEN** a prepush runs `openspec.check`
- **THEN** each of those checks is reported passed earlier, each check without `paths:` runs, and the step's command line holds no `--all`

#### Scenario: `--all` runs every extract and check {#testing/FR-1290/S3}
- **GIVEN** the pass stores of S1 and S2
- **WHEN** `mix prepush --all` runs
- **THEN** every package's catalogue is extracted and every `openspec.check` check runs

### Requirement: `testing/FR-1291` - the prepush log names what bounded its tests

In a prepush, the test step SHALL print, as each lane ends, one line `lane NAME: T tests, A async modules, S sync modules, W s`, with `W` the lane's wall seconds, and at its end the ten rows of `testing/FR-1245` that bounded it most instead of five. The lines SHALL change no test and fail no gate.

#### Scenario: a lane's totals {#testing/FR-1291/S1}
- **GIVEN** a lane of three modules, two async with 4 tests each and one sync with 2 tests, that ran for 12 seconds
- **WHEN** the lane ends in a prepush
- **THEN** the log holds `lane NAME: 10 tests, 2 async modules, 1 sync modules, 12 s`

#### Scenario: ten bounding rows {#testing/FR-1291/S2}
- **GIVEN** recorded durations for twelve modules
- **WHEN** the test step of a prepush ends
- **THEN** the log holds ten serial rows, ranked as `mix gatehouse.durations --serial` ranks them

#### Scenario: precommit keeps five {#testing/FR-1291/S3}
- **GIVEN** the durations of S2
- **WHEN** the test step of `mix precommit` ends
- **THEN** its log holds five serial rows
