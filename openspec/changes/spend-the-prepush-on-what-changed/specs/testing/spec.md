## ADDED Requirements

### Requirement: `testing/FR-1124` - a package's lanes wait only for the builds they read

In a push gate, a lane of the suites step SHALL start once `compile` and every build-writing step's work on that lane's package and the packages it depends on have passed, and SHALL NOT wait for a build writer's work on any other package. `boundary.packages` SHALL report each package as it finishes it, so its lanes can start before the step ends.

#### Scenario: an unrelated package still compiling {#testing/FR-1124/S1}
- **GIVEN** a push gate whose `boundary.packages` has finished package A and is still compiling package B, which A does not depend on
- **WHEN** A's lane is ready
- **THEN** it starts before `boundary.packages` ends

#### Scenario: a dependency still compiling {#testing/FR-1124/S2}
- **GIVEN** the state of S1, where package C depends on B
- **WHEN** C's lane is ready
- **THEN** it starts only after `boundary.packages` has finished B

### Requirement: `testing/FR-1125` - a static step skips a project whose inputs already passed

`boundary.packages` and `sobelow` SHALL record a project as passed in the pass store under a hash of its inputs, and SHALL skip, printing it as passed on that hash, a project whose hash has a recorded pass. For `sobelow` the inputs SHALL be the project's files outside `test/`, `deps/` and `_build/`, the step's configuration and the tool's version. For `boundary.packages` they SHALL be those, the lock, and the files of each path dependency the project compiles against at runtime; a path dependency declared `only:` a subset of `[:dev, :test]` SHALL enter only through the files the project's `mix.exs` evaluates from it and the files of its modules the project's `lib` names, whatever its `runtime:`. A project with an input that cannot be hashed, or whose dependency declarations cannot be read, SHALL be run. A failure, a finding or an interrupted run SHALL record no pass, and `mix prepush --all` SHALL run every project.

#### Scenario: an unchanged package {#testing/FR-1125/S1}
- **GIVEN** two fixture packages, both recorded passing `boundary.packages` and `sobelow`
- **WHEN** one source file of the first changes and the gate runs both steps
- **THEN** each step runs the first package and prints the second as passed on its hash

#### Scenario: a path dependency changed {#testing/FR-1125/S2}
- **GIVEN** the state of S1, where the second package depends on the first by path
- **WHEN** a module of the first that the second calls changes
- **THEN** `boundary.packages` runs both packages

#### Scenario: a finding records nothing {#testing/FR-1125/S3}
- **GIVEN** a fixture package with a Sobelow finding not in its skips file
- **WHEN** the step runs twice on the same tree
- **THEN** both runs scan the package and fail

#### Scenario: a dev-only dependency changed {#testing/FR-1125/S4}
- **GIVEN** two fixture packages recorded passing both steps, where the second declares the first `only: :test` with no `runtime:` option, and again `only: [:dev, :test], runtime: false`, and its `mix.exs` evaluates one file of it
- **WHEN** a `lib` module of the first changes
- **THEN** both steps run the first package and print the second as passed; when instead the evaluated file changes, `boundary.packages` runs both and `sobelow` runs only the first

#### Scenario: sobelow ignores dependencies {#testing/FR-1125/S5}
- **GIVEN** the runtime path dependency of S2
- **WHEN** a module of the first package changes
- **THEN** `sobelow` runs the first package only, and `boundary.packages` runs both, as in S2

### Requirement: `testing/FR-1289` - packages compile alone skips a package whose inputs passed

`packages compile alone` SHALL record each package it compiled alone as passed in the pass store under the project hash of `testing/FR-1125`, and SHALL skip, printing it as passed on that hash, a package whose hash has a recorded pass. The starter product's install, boot and run SHALL be keyed on the hashes of every kernel package and the starter's template together, and SHALL run when any of them has no pass. A failure or an interrupted run SHALL record no pass, and `mix prepush --all` SHALL compile every package and run the starter.

#### Scenario: one changed package compiles alone {#testing/FR-1289/S1}
- **GIVEN** a pass store holding a pass for every package and the starter, and a lane that edits one file in `packages/lagrange_resource/lib`
- **WHEN** `packages compile alone` runs
- **THEN** `lagrange_resource` and each package of the step that compiles against it run, every other package is printed passed on its hash, and the starter runs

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

### Requirement: `testing/FR-1306` - `sobelow` and `packages compile alone` pass earlier on their inputs

When every project of `sobelow` is skipped on its `testing/FR-1125` hash, or every package of `packages compile alone` is skipped on its `testing/FR-1289` hash, the step SHALL start no scan or compile process, SHALL end within 5 seconds, and SHALL be printed and counted with the steps passed earlier in the run's summary. A step with at least one project to run SHALL run as those requirements say and SHALL NOT be counted as passed earlier.

#### Scenario: an unchanged package tree passes earlier {#testing/FR-1306/S1}
- **GIVEN** a fixture repository whose every project has a recorded pass of both steps on its hash
- **WHEN** a commit changes only a Markdown file and the gate runs
- **THEN** each step ends within 5 s, no `sobelow` or `mix compile` process starts, and the summary counts both among the steps passed earlier

#### Scenario: a changed package runs {#testing/FR-1306/S2}
- **GIVEN** the state of S1
- **WHEN** one source file of one package changes and the gate runs
- **THEN** each step runs the projects whose hash has no pass, and neither step is counted as passed earlier
