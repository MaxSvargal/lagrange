## ADDED Requirements

### Requirement: `testing/FR-1378` - a step that cannot fail from load reports its overload red at once

A gate step SHALL be load-steady when it declares `load: :steady`, or
declares no `load:` and runs a `Gatehouse.Check` (`check:` set), whose
findings are a function of the project's files. Every other step SHALL be
load-sensitive: one that declares `load: :sensitive`, and one that declares
no `load:` and runs no check. A load-steady step that ended failed with its
highest sampled load at or over its seat's ceiling SHALL be failed at once,
as a step that failed under the ceiling is: it SHALL not rerun under
`testing/FR-1349`, SHALL not wait for a seat, and SHALL count as a cheap red
under `testing/FR-1308` when its tier is cheap. Its report SHALL name its
seat, its highest load, the ceiling and that it was not rerun because it is
load-steady, and its `gate_step` event SHALL keep `load_max` and `ceiling`.
A load-sensitive step SHALL keep the rerun of `testing/FR-1349`. A `load:`
value other than `:sensitive` or `:steady` SHALL be refused when the gate
builds its steps, naming the step.

#### Scenario: a steady step's overload red fails at once {#testing/FR-1378/S1}
- **GIVEN** a prepush whose `format` step declares `load: :steady` and fails at a highest load of 52 against ceiling 21, and a remote seat at load 6 against 24
- **WHEN** the step ends
- **THEN** `format` is failed with a line naming `mac`, load 52, ceiling 21 and that it is load-steady and was not rerun, no rerun or wait starts, no ssh call names `step:format`, no `step_overload` event is written and the gate fails

#### Scenario: an undeclared step keeps the rerun {#testing/FR-1378/S2}
- **GIVEN** the prepush of S1 whose failing step is `affected`, which declares no `load:` and runs no check
- **WHEN** the step ends
- **THEN** `affected` reruns once on the remote seat as `testing/FR-1349` says

#### Scenario: a check is steady unless it declares otherwise {#testing/FR-1378/S3}
- **GIVEN** the prepush of S1 with two failing steps over the ceiling, each running a `Gatehouse.Check`: `doc_links`, which declares no `load:`, and `probe`, which declares `load: :sensitive`
- **WHEN** both end
- **THEN** `doc_links` is failed at once with the load-steady line and `probe` reruns once

#### Scenario: a steady overload red in the cheap tier stops the run {#testing/FR-1378/S4}
- **GIVEN** a precommit whose cheap `format` step declares `load: :steady` and fails at a highest load of 52 against ceiling 21 while a later step has not started
- **WHEN** `format` ends
- **THEN** the cheap stop of `testing/FR-1308` applies: the later step does not run and the gate fails on `format`

### Requirement: `testing/FR-1379` - one gate run's overload reruns share one wait for a seat

The overload reruns of one gate run SHALL share one deadline for finding a
seat under its ceiling: it SHALL begin when the first rerun of that gate run
begins to look for a seat, and SHALL end 10 minutes later, or after
`GATEHOUSE_OVERLOAD_WAIT_MS` when it is set, however many overload reds wait
on it. A rerun that found a seat SHALL run to its end whether or not the
deadline passes meanwhile; the deadline bounds only the wait for a seat. A
seat whose reading fails or does not answer SHALL count as over its ceiling
for that look and SHALL be named in the wait line with its error. When the
deadline passes with no seat under its ceiling, the red being waited on and
every later overload red of that gate run SHALL be failed at once, each with
the line naming every seat's load and ceiling, and the gate SHALL print the
minutes it waited once.

#### Scenario: two overload reds wait once {#testing/FR-1379/S1}
- **GIVEN** a prepush with two load-sensitive steps that both fail at a highest load of 52 against ceiling 21, a remote seat at load 30 against 24, and a wait of 2 s
- **WHEN** the reruns look for a seat
- **THEN** both steps are failed with the line naming both seats' loads and ceilings, the gate prints the wait once, and the rerun phase ends in under 4 s

#### Scenario: a seat that does not answer counts as over {#testing/FR-1379/S2}
- **GIVEN** the prepush of S1 with one failing step and a remote seat whose ssh exits 255
- **WHEN** the rerun looks for a seat
- **THEN** the step is failed after the wait with a line naming the remote seat as not answering and the local seat's load and ceiling, and no ssh call names the step

#### Scenario: a seat that comes under its ceiling serves every waiting red {#testing/FR-1379/S3}
- **GIVEN** the prepush of S1 whose remote seat comes down to load 6 against 24 during the wait, and a wait of 60 s
- **WHEN** the reruns look for a seat
- **THEN** both steps rerun on the remote seat, one after the other, within the one wait
