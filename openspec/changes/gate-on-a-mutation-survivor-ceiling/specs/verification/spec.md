## ADDED Requirements

Reason (`verification/FR-1214`): a product that wants a floor on how many faults its tests catch writes its own mutation engine, because `mix gatehouse.mutate` cannot fail a gate and cannot be told which database the mutants run in.

### Requirement: `verification/FR-1214` - a gate step fails when the survivors of the changed functions pass a ceiling

The gate step `mutation_ceiling` SHALL mutate the functions the diff against the base touches (`verification/FR-021`) and SHALL compute the survivor share, `survived + uncovered` over `killed + timeout + survived + uncovered`. When the share is greater than the row of the file named by `mutation: [ceiling: PATH]`, the step SHALL fail and SHALL list each survivor with its file, line and operator. A share equal to the row SHALL pass. A diff with no mutant SHALL pass. When no ceiling file exists, or `ceiling:` is unset, the step SHALL end `warned` naming the share and the command that writes a row. When a mutant ended `not_run`, the step SHALL end `warned` naming each file and its log, and SHALL NOT end `ok`. No preset SHALL list the step.

#### Scenario: a share over the row fails {#verification/FR-1214/S1}
- **GIVEN** a row of `0.250` and a diff whose mutants give 2 survivors of 4 scored
- **WHEN** the step runs
- **THEN** it fails and lists the 2 survivors as `file:line operator`

#### Scenario: a share at the row passes {#verification/FR-1214/S2}
- **GIVEN** a row of `0.500` and the same 2 survivors of 4 scored
- **WHEN** the step runs
- **THEN** it passes

#### Scenario: no row is a warning {#verification/FR-1214/S3}
- **GIVEN** a diff with survivors and no ceiling file
- **WHEN** the step runs
- **THEN** it ends `warned`, names the measured share and the `--write-ceiling` command, and does not fail

#### Scenario: an unrun mutant is never green {#verification/FR-1214/S4}
- **GIVEN** a row of `0.900`, a diff whose only mutants ended `not_run` because the unmutated suite failed
- **WHEN** the step runs
- **THEN** it ends `warned` naming the file and the log, not `ok`

#### Scenario: no preset lists it {#verification/FR-1214/S5}
- **WHEN** the steps of every preset in `Gatehouse.Preset` are listed for every gate
- **THEN** none is `mutation_ceiling`

### Requirement: `verification/FR-1215` - the ceiling is written only downward

`mix gatehouse.mutate --all --write-ceiling` SHALL mutate every clause of every file `mutation: [sources:]` matches, and SHALL write the survivor share rounded up to three decimals to the `ceiling:` file when the file is missing or holds a greater row. It SHALL NOT raise a row: a share above the row SHALL exit 1 naming both and write nothing. It SHALL write nothing, and exit 1, when any mutant ended `not_run`. `--check` with `--all` SHALL exit 1 above the row and 0 otherwise, without writing.

#### Scenario: a lower share lowers the row {#verification/FR-1215/S1}
- **GIVEN** a row of `0.300` and a whole run whose share is `0.2041`
- **WHEN** `--all --write-ceiling` runs
- **THEN** the file reads `0.205`

#### Scenario: a higher share never raises the row {#verification/FR-1215/S2}
- **GIVEN** a row of `0.200` and a whole run whose share is `0.35`
- **WHEN** `--all --write-ceiling` runs
- **THEN** it exits 1 naming `0.35` and `0.200`, and the file is unchanged

#### Scenario: a first run writes a row {#verification/FR-1215/S3}
- **GIVEN** no ceiling file and a whole run whose share is `0.1`
- **WHEN** `--all --write-ceiling` runs
- **THEN** the file reads `0.100`

#### Scenario: an unrun mutant writes nothing {#verification/FR-1215/S4}
- **GIVEN** a whole run with one mutant `not_run`
- **WHEN** `--all --write-ceiling` runs
- **THEN** it exits 1 and the file is unchanged

### Requirement: `verification/FR-1216` - mutants run in the product's own test database

`mutation: [partition_suffix:]` SHALL be appended to the `MIX_TEST_PARTITION` of the environment `mix gatehouse.mutate` is started in (empty when unset) and the result SHALL be that variable for every suite a run starts, after `mutation: [env:]`. `mutation: [jobs:]` SHALL be the default of `--jobs`, and `--jobs` SHALL win. The diff scope, the step and `--all` SHALL use the same engine, settings and outcomes.

#### Scenario: the partition gets a suffix {#verification/FR-1216/S1}
- **GIVEN** `partition_suffix: "_mutants"` and `MIX_TEST_PARTITION=3` in the caller's environment
- **WHEN** a run starts a suite
- **THEN** that suite's `MIX_TEST_PARTITION` is `3_mutants`; with the variable unset it is `_mutants`

#### Scenario: the flag beats the setting {#verification/FR-1216/S2}
- **GIVEN** `jobs: 4`
- **WHEN** a run is asked `--jobs 2`
- **THEN** it runs at most 2 mutants at once

## MODIFIED Requirements

### Requirement: `verification/FR-020` — mutation testing runs only when asked

`mix mutate` SHALL run only when a person or an agent invokes it, or when a product lists the gate step `mutation_ceiling` (`verification/FR-1214`) among its own gate's steps. No
`precommit`, `prepush`, `verify`, `test.lanes` or `test.affected` step other than that one, no
git hook and no CI workflow SHALL invoke it, directly or through a
function it calls. Its results SHALL NOT fail any gate except through that step.

#### Scenario: no gate runs the task {#verification/FR-020/S1}
- **WHEN** the repository's gate aliases, the functions they call, its git hooks and its CI workflows are read
- **THEN** a `mutate` alias exists and none of them invokes `mix mutate` except through the step `mutation_ceiling`, which no gate of this repository lists
