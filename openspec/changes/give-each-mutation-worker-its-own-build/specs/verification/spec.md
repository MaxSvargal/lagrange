## ADDED Requirements

### Requirement: `verification/FR-9118` - each mutation worker builds in its own folder

When `mix gatehouse.mutate` runs with more than one job, each worker SHALL run its `mix test` children with a `MIX_BUILD_PATH` of its own, seeded once per run from the app's test build by hard links, and no two children running at the same time SHALL write the same build folder. With one job the children SHALL use the app's build as before. The worker folders SHALL be removed when the run ends.

#### Scenario: parallel workers never share a build folder {#verification/FR-9118/S1}
- **GIVEN** a fixture project with 6 mutants and `--jobs 3`
- **WHEN** the run records the `MIX_BUILD_PATH` each child saw and when it ran
- **THEN** no two overlapping children saw the same path, and none saw the app's own `_build/test`

#### Scenario: one job keeps the shared build {#verification/FR-9118/S2}
- **GIVEN** the same fixture with `--jobs 1`
- **WHEN** the run ends
- **THEN** every child built into the app's own build, and no worker folder was created

### Requirement: `verification/FR-9119` - an infrastructure failure or a kill that does not repeat is not a kill

A mutant run that exits non-zero, other than the invalid-mutant status, with no failed test recorded in its catch file SHALL be re-run once alone; if it fails the same way again it SHALL end `infra` with its log tail, and if the re-run fails a test it SHALL end `killed`. A mutant killed while more than one job ran SHALL be confirmed by re-running its catching test file alone; a kill that does not repeat SHALL end `flaky`. The report SHALL count `infra` and `flaky` apart from `killed` and `survived`, and neither SHALL count as killed. Each kill SHALL name what made it: an `assertion` of the catching test, a `raise` (any other failure of that test) or `setup` (its module's `setup_all` failed, so the test never ran), and the summary and the report SHALL count the three apart.

#### Scenario: a build error is infra, not a kill {#verification/FR-9119/S1}
- **GIVEN** a fixture mutant whose child exits 1 after writing a `File.Error` on a build path and before any test fails, on both runs
- **WHEN** the run scores it
- **THEN** it ends `infra` with the log tail, and the summary shows `1 infra` and `0 killed`

#### Scenario: a kill under load that does not repeat is flaky {#verification/FR-9119/S2}
- **GIVEN** a fixture mutant whose catching test fails only while another child runs, with `--jobs 2`
- **WHEN** the run confirms the kill by running that test file alone
- **THEN** the mutant ends `flaky`, not `killed`

### Requirement: `verification/FR-9120` - mutation selects tests by tag

`mix gatehouse.mutate` SHALL accept `--tests-tag TAG` and `--exclude-tag TAG`, each repeatable, and SHALL pass them to every baseline and mutant `mix test` child as `--only TAG` and `--exclude TAG`. A mutant whose selected tests run no test SHALL end `uncovered`, not `survived`.

#### Scenario: the derived suites alone {#verification/FR-9120/S1}
- **GIVEN** an app whose mounted derived suites carry the `derived` tag and whose hand tests do not
- **WHEN** `mix gatehouse.mutate --file F --tests-tag derived` runs
- **THEN** every child ran with `--only derived`, and a mutant only a hand test kills ends `survived`

#### Scenario: a tag that selects nothing is uncovered {#verification/FR-9120/S2}
- **GIVEN** the same app and a tag no test carries
- **WHEN** `mix gatehouse.mutate --file F --tests-tag none_here` runs
- **THEN** every mutant ends `uncovered`
