## ADDED Requirements

### Requirement: `testing/FR-1832` - a gate keeps going past a red unless the run stops at its first red

A gate run SHALL run every step past a failed step and SHALL start every test lane of a step past a failed lane, unless `GATEHOUSE_KEEP_GOING` is `0`; unset, it SHALL keep going. `mix gatehouse.run GATE --stop-at-first-red`, and so `mix prepush --stop-at-first-red` and `mix precommit --stop-at-first-red`, SHALL run as under `GATEHOUSE_KEEP_GOING=0`. Under `GATEHOUSE_KEEP_GOING=0` the stop rules of `testing/FR-1073` and `testing/FR-1308` SHALL hold as written; otherwise a red of the prepush cheap stage or a fast red SHALL stop no step. The run SHALL fail when any step failed, and its summary SHALL list every failed step.

#### Scenario: every step runs past a red {#testing/FR-1832/S1}
- **GIVEN** a prepush of three steps run one after another, the first two of which fail, and no `GATEHOUSE_KEEP_GOING`
- **WHEN** the gate runs
- **THEN** all three steps start, the summary lists the first two as failed and the third as ok, and the gate fails

#### Scenario: a run that stops at its first red {#testing/FR-1832/S2}
- **GIVEN** the steps of S1
- **WHEN** the gate runs under `GATEHOUSE_KEEP_GOING=0`, and again as `mix gatehouse.run prepush --stop-at-first-red`
- **THEN** in both only the first step starts and the others are listed `not run: cheap red in` the first

#### Scenario: a cheap red stops nothing by default {#testing/FR-1832/S3}
- **GIVEN** the run of `testing/FR-1308/S1`, with no `GATEHOUSE_KEEP_GOING` and again with `GATEHOUSE_KEEP_GOING=1`
- **WHEN** the gate runs
- **THEN** in both `affected` starts after `compile` and passes, `loop.rehearsal` is listed failed, no row reads `cheap red`, and the gate fails

### Requirement: `testing/FR-1833` - each red is said and recorded the moment it lands

When a step fails, the gate SHALL print at once on stderr one line `gatehouse: red STEP: LINE`, LINE the first non-blank line of the step's failure, and SHALL append one JSON line to `.gatehouse/reds.jsonl` under the run's root, holding `step`, `file` and `line` of the first `*_test.exs:N` the failure names (null when none), `failure` (LINE) and `at` (ISO 8601). A gate run's start SHALL empty that file and, where `.gatehouse/.gitignore` is absent, write one naming the file and itself, so git does not see them. A file that cannot be written SHALL NOT fail the run. The loop host's mix shim SHALL bring back the record a command wrote on its seat with the files it changed, replacing the local untracked record.

#### Scenario: a red is said and recorded before the run ends {#testing/FR-1833/S1}
- **GIVEN** a prepush whose first step fails naming `test/a_test.exs:12` and whose second step reads `.gatehouse/reds.jsonl` while it runs
- **WHEN** the gate runs
- **THEN** the line `gatehouse: red tests: 1) test a red (ATest)` is printed before the second step reads, and the second step reads one row with `step` `tests`, `file` `test/a_test.exs`, `line` 12, that `failure` and an ISO 8601 `at`

#### Scenario: a run's start empties the record, which git does not see {#testing/FR-1833/S2}
- **GIVEN** a `.gatehouse/reds.jsonl` holding a row of an earlier run
- **WHEN** a green gate runs
- **THEN** the file is empty and `git status --porcelain` prints nothing

#### Scenario: the record of a seat run comes back {#testing/FR-1833/S3}
- **GIVEN** a loop host whose mix runs on a seat, and a command that writes a record of reds there and fails
- **WHEN** the command runs twice
- **THEN** after each run the work tree's record is the one that run wrote, and `git status --short` shows no `.gatehouse` file

## MODIFIED Requirements

### Requirement: `testing/FR-1308` - a red in the cheap stage ends a prepush before its expensive steps

When a step of the prepush cheap stage (`testing/FR-1309`) fails in a run that stops at its first red (`testing/FR-1832`), the gate SHALL let every other cheap step that has started finish and print its findings, SHALL stop each running step outside the cheap stage within 5 s, and SHALL start no further step. The summary SHALL name the failed cheap step and list each stopped or never-started step as `not run: cheap red in <step>`, and the gate SHALL exit 1 and record no pass for a stopped step. A step outside the cheap stage SHALL start when it is ready, as it does without this rule, and a red outside the cheap stage SHALL stop nothing. `mix prepush --all` and `GATEHOUSE_CHEAP_STOP=0` SHALL run every step as if this rule did not exist.

#### Scenario: a cheap red keeps affected from starting {#testing/FR-1308/S1}
- **GIVEN** a prepush under `GATEHOUSE_KEEP_GOING=0` whose cheap stage holds `loop.rehearsal`, `text` and `openspec.check`, and whose `affected` step waits for `compile`
- **WHEN** `loop.rehearsal` fails 12 s into the run and `text` and `openspec.check` pass at 30 s and 57 s
- **THEN** `affected` never starts, the findings of all three cheap steps print, the summary lists `affected` as `not run: cheap red in loop.rehearsal`, and the gate exits 1

#### Scenario: a running expensive step is stopped {#testing/FR-1308/S2}
- **GIVEN** the prepush of S1 with `boundary.packages`, outside the cheap stage, running for 40 s
- **WHEN** the cheap step `text` fails at 45 s
- **THEN** `boundary.packages` ends by 50 s, records no pass, and the summary lists it as `not run: cheap red in text`

#### Scenario: keep-going does not keep it going {#testing/FR-1308/S3}
- **GIVEN** `GATEHOUSE_KEEP_GOING=1` in the environment of the run of S1
- **WHEN** it runs as `mix prepush --stop-at-first-red`
- **THEN** the outcome is that of S1

#### Scenario: the explicit whole run {#testing/FR-1308/S4}
- **GIVEN** the run of S1 started as `mix prepush --all`, and again with `GATEHOUSE_CHEAP_STOP=0`
- **WHEN** each runs
- **THEN** `affected` starts after `compile` in both, and each step's status and the exit code equal those of the gate without this rule

#### Scenario: a green run waits for nothing {#testing/FR-1308/S5}
- **GIVEN** a prepush whose cheap steps all pass
- **WHEN** it runs, and the same tree runs with `GATEHOUSE_CHEAP_STOP=0`
- **THEN** every step outside the cheap stage starts within 1 s of its start in the second run

#### Scenario: an expensive red stops nothing {#testing/FR-1308/S6}
- **GIVEN** a prepush whose `boundary.packages`, outside the cheap stage, fails at 1,200 s while `affected` runs
- **WHEN** the gate goes on
- **THEN** `affected` runs to its end and the gate reports every failure as under `testing/FR-1238`
