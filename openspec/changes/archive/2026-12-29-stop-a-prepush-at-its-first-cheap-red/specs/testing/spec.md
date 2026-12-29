## ADDED Requirements

### Requirement: `testing/FR-1308` - a red in the cheap stage ends a prepush before its expensive steps

When a step of the prepush cheap stage (`testing/FR-1309`) fails, the gate SHALL let every other cheap step that has started finish and print its findings, SHALL stop each running step outside the cheap stage within 5 s, and SHALL start no further step, whatever `GATEHOUSE_KEEP_GOING` says. The summary SHALL name the failed cheap step and list each stopped or never-started step as `not run: cheap red in <step>`, and the gate SHALL exit 1 and record no pass for a stopped step. A step outside the cheap stage SHALL start when it is ready, as it does without this rule, and a red outside the cheap stage SHALL stop nothing. `mix prepush --all` and `GATEHOUSE_CHEAP_STOP=0` SHALL run every step as if this rule did not exist.

#### Scenario: a cheap red keeps affected from starting {#testing/FR-1308/S1}
- **GIVEN** a prepush whose cheap stage holds `loop.rehearsal`, `text` and `openspec.check`, and whose `affected` step waits for `compile`
- **WHEN** `loop.rehearsal` fails 12 s into the run and `text` and `openspec.check` pass at 30 s and 57 s
- **THEN** `affected` never starts, the findings of all three cheap steps print, the summary lists `affected` as `not run: cheap red in loop.rehearsal`, and the gate exits 1

#### Scenario: a running expensive step is stopped {#testing/FR-1308/S2}
- **GIVEN** `boundary.packages`, outside the cheap stage, running for 40 s
- **WHEN** the cheap step `text` fails at 45 s
- **THEN** `boundary.packages` ends by 50 s, records no pass, and the summary lists it as `not run: cheap red in text`

#### Scenario: keep-going does not keep it going {#testing/FR-1308/S3}
- **GIVEN** `GATEHOUSE_KEEP_GOING=1` and the run of S1
- **WHEN** the gate runs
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

### Requirement: `testing/FR-1309` - the cheap stage is the prepush steps measured as cheap

The cheap stage of a prepush SHALL be the steps with at least 5 passing `gate_step` events of the `prepush` gate among its last 50, whose median passing seconds is under `GATEHOUSE_CHEAP_STEP_SECONDS` (60 when unset). A step with fewer than 5 recorded passes SHALL be outside the cheap stage. The gate SHALL print the names of the cheap stage's steps in one line before its first step starts.

#### Scenario: a short step is cheap {#testing/FR-1309/S1}
- **GIVEN** 20 passing `gate_step` events of `loop.rehearsal` with a median of 12 s, and 20 of `boundary.packages` with a median of 1,274 s
- **WHEN** a prepush starts
- **THEN** its stage line names `loop.rehearsal` and not `boundary.packages`

#### Scenario: an unmeasured step is not cheap {#testing/FR-1309/S2}
- **GIVEN** a new step with 4 passing events of 3 s each
- **WHEN** a prepush starts and that step fails
- **THEN** the stage line leaves it out, and its red stops no other step

#### Scenario: the threshold is a setting {#testing/FR-1309/S3}
- **GIVEN** `openspec.check` with a median of 57 s and `GATEHOUSE_CHEAP_STEP_SECONDS=30`
- **WHEN** a prepush starts
- **THEN** the stage line leaves out `openspec.check`
