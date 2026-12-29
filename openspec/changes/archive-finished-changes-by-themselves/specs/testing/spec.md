## MODIFIED Requirements

### Requirement: `testing/FR-016` — every spec scenario is linked to a live test

A scenario SHALL be linked when a test in an app or package test tree carries
a subject key equal to the scenario's id, or starting with the id followed by
`/`. A test MAY carry a list of keys; each key links its scenario. Tests in
archived changes do not link anything.

A scenario in a living spec with no linked test SHALL be reported, unless the
unlinked-scenario baseline holds its id. That baseline SHALL only shrink:
- a baselined scenario that becomes linked is reported until its row is
  removed;
- a row for a scenario no living spec holds is reported until it is removed.

A test key whose leading segments name a scenario or requirement id that no
living spec and no active change holds SHALL be reported.

A tag key given twice at one level (above one test, or twice by `@moduletag` or
`@describetag`) SHALL be reported, with the file, the line of the last and the
list form that holds every value: ExUnit keeps only the last one, so the
scenario of the first loses its test.

#### Scenario: an unlinked new scenario is reported {#testing/FR-016/S1}
- **WHEN** a living spec holds a scenario no test key names and the baseline does not list it
- **THEN** the link check fails, naming the scenario id and its spec file

#### Scenario: a behaviour suffix links the scenario {#testing/FR-016/S2}
- **WHEN** a live test is keyed `<scenario id>/<behaviour>`
- **THEN** the scenario counts as linked and is not reported

#### Scenario: a linked scenario leaves the baseline {#testing/FR-016/S3}
- **WHEN** the baseline lists a scenario that a live test now names
- **THEN** the link check fails, asking for the row to be removed

#### Scenario: a key naming a removed scenario is reported {#testing/FR-016/S4}
- **WHEN** a test is keyed with a scenario id that no living spec and no active change holds
- **THEN** the link check fails, naming the test's file, line and key

#### Scenario: an archived contract test links nothing {#testing/FR-016/S5}
- **WHEN** the only test naming a scenario sits in an archived change's contract directory
- **THEN** the scenario is reported as unlinked

#### Scenario: a list of keys links every scenario in it {#testing/FR-016/S6}
- **WHEN** one live test is keyed with a list of two scenario ids
- **THEN** both scenarios count as linked and neither is reported as held by two tests

#### Scenario: a tag key given twice above one test is reported {#testing/FR-016/S7}
- **WHEN** two `@tag scenario:` lines with two ids stand above one test
- **THEN** the link check fails, naming the file, the line of the second and `@tag scenario: [a, b]` with both ids

### Requirement: `testing/FR-080` — a promoted grader is a ledger row, not an archived copy

The promotion ledger SHALL hold one row per promoted contract test. Each row
SHALL give the archived change, the test's path within that change, and the
live test file that now grades its behaviour. An archived change SHALL keep
no `contract/` directory. Its `contract.yaml` SHALL remain.

`mix gatehouse.openspec.archive` SHALL write these rows and delete the archived
`contract/` files itself. The live test of a contract test is the one a row
written before the archive names, else the test file of the suite keyed by most
of its scenarios, else a scenario id a test under an `upstream:` root keys. A
contract test with none SHALL refuse the archive, named with its scenarios,
before anything is written.

`mix openspec.check` SHALL fail, naming each offending row or path, when:
- a `test:` path under `contract/` in an archived change's `contract.yaml` has
  no row;
- a row's live test file does not exist;
- a row's archived change directory does not exist;
- two rows share an archived change and test path;
- any file remains under an archived change's `contract/` directory.

#### Scenario: a declared test with a resolving row passes {#testing/FR-080/S1}
- **GIVEN** an archived change whose `contract.yaml` declares `test: contract/a_test.exs`, and no `contract/` directory
- **WHEN** the ledger has a row for that change and `contract/a_test.exs` naming a live test file that exists
- **THEN** the archived-scenarios step of `mix openspec.check` passes

#### Scenario: a declared test with no row fails, named {#testing/FR-080/S2}
- **WHEN** an archived `contract.yaml` declares `test: contract/a_test.exs` and the ledger has no row for it
- **THEN** the step fails, naming the archived change and `contract/a_test.exs`

#### Scenario: a row naming a missing live test fails, named {#testing/FR-080/S3}
- **WHEN** a ledger row names a live test file that does not exist
- **THEN** the step fails, naming the row and the missing path

#### Scenario: a file left in an archived contract directory fails {#testing/FR-080/S4}
- **WHEN** a file exists under `openspec/changes/archive/<change>/contract/`
- **THEN** the step fails, naming the file

#### Scenario: a row for an archived change that does not exist fails {#testing/FR-080/S5}
- **WHEN** a ledger row names an archived change directory that does not exist
- **THEN** the step fails, naming the row

#### Scenario: two rows with one key fail {#testing/FR-080/S6}
- **WHEN** two ledger rows name the same archived change and test path
- **THEN** the step fails, naming the key

#### Scenario: an archive promotes its contract tests {#testing/FR-080/S7}
- **WHEN** a change is archived whose two contract tests each have a suite test keyed by their scenario
- **THEN** the ledger holds a row for each under the archived name, the archived change has no `contract/` directory, and the archived-scenarios step passes

#### Scenario: an archive with an ungraded contract test is refused {#testing/FR-080/S8}
- **WHEN** a change is archived with a contract test no live test grades
- **THEN** the command exits non-zero naming the test and its scenario ids, and the tree is unchanged
