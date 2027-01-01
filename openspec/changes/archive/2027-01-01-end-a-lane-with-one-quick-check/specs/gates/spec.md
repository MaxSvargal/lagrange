## ADDED Requirements

### Requirement: `gates/FR-2003` - one quick check ends a lane

`mix gatehouse.handback --quick` SHALL check the checkout it runs in, uncommitted work included, over the files that
differ from where HEAD left the base (`--base REF`, else the configured base). It SHALL merge, fetch and record nothing.
It SHALL run, in one child of the gate's environment, `compile` with warnings as errors and `format` of the changed
files, and, once it compiled, side by side Credo of the changed files, when the project has it, and the gate steps
`handback: [quick: [STEP]]` names; without that key, those of `source_rules`, `text`, `migrations.check` and
`lagrange.migrations.check` the gates declare. It SHALL compile once.

A red SHALL be printed as one line per finding, `FILE:LINE: STEP: MESSAGE`, without the output of the run, and exit 1. A
finding of a step other than `compile` in a file the lane did not change SHALL be named as such and SHALL not fail the
command. A step that did not run or gave no verdict, a named step no gate declares, a child that ended before its last
step, and a lane with no base to diff against SHALL each be printed as `not checked: NAME: REASON` and SHALL exit 75
when nothing is red. A pass SHALL name what was checked and the precommit steps left to the train.

With `--tests` it SHALL then run once, together, the test files that the tasks the lane ticked since the base name after
`Verify` in the `tasks.md` of their change. A named file that is no single file of the tree, or that the run did not
select, and a lane whose ticked tasks name none SHALL be `not checked: tests`.

#### Scenario: a warning in a changed file {#gates/FR-2003/S1}
- **GIVEN** a lane whose new `lib/new.ex` compiles with an unused variable on line 3
- **WHEN** `mix gatehouse.handback --quick` runs
- **THEN** its first line is `lib/new.ex:3: compile:` and the warning, the steps after the compile are `not checked`, and it exits 1

#### Scenario: only the lane's files are judged {#gates/FR-2003/S2}
- **GIVEN** a base with an unformatted `lib/old.ex` and a lane that adds a formatted `lib/new.ex`
- **WHEN** the command runs
- **THEN** it exits 0 and names the checked steps and the precommit steps it left to the train
- **AND** with `lib/new.ex` unformatted it exits 1 and names that file alone

#### Scenario: a check that could not run {#gates/FR-2003/S3}
- **GIVEN** a setting that names a step no gate declares, a step the host could not run, or a child that was killed
- **WHEN** the command runs
- **THEN** it prints `not checked:` with the name and the reason and exits 75

#### Scenario: a finding the lane did not make {#gates/FR-2003/S4}
- **GIVEN** a step that is red over a file the lane did not change
- **WHEN** the command runs
- **THEN** it names the finding as one in a file the lane did not change and exits 0
- **AND** with a second finding of that step in a file the lane changed it prints that one and exits 1

#### Scenario: the tests of the ticked tasks {#gates/FR-2003/S5}
- **GIVEN** a lane that ticked two tasks, each with a test file after its `Verify`, beside a task ticked before the base and an open one
- **WHEN** the command runs with `--tests`
- **THEN** one run holds those two files and no other, and a failed test is printed as its file, line and name

#### Scenario: a named test that did not run {#gates/FR-2003/S6}
- **GIVEN** a ticked task whose test file is gone or not selected, or a lane whose ticked tasks name none
- **WHEN** the command runs with `--tests`
- **THEN** it prints `not checked: tests:` with the reason and exits 75
