## ADDED Requirements

### Requirement: `testing/FR-1321` - a step that fails fast and needs only compile ends the prepush

A `prepush` step that fails within `GATEHOUSE_CHEAP_STEP_SECONDS` (60 when
unset) of its own start, and whose `needs` hold nothing beyond `compile`,
SHALL count as a cheap red for `testing/FR-1308` in that run, whether or
not `testing/FR-1309` names the step in its stage. The gate SHALL then
behave as `testing/FR-1308` says: let the cheap steps that started finish,
stop each running step outside the stage, start none, and list each as
`not run: cheap red in <step>`. `mix prepush --all` and
`GATEHOUSE_CHEAP_STOP=0` SHALL turn this off as they do for
`testing/FR-1308`. A step that fails after the threshold, or that needs a
step beyond `compile`, SHALL stop nothing under this rule.

#### Scenario: a red rehearsal ends the run {#testing/FR-1321/S1}
- **GIVEN** a prepush whose stage line is empty (fewer than 5 recorded passes for each step) and whose `affected` step waits for `compile`
- **WHEN** `loop.rehearsal`, needing only `compile`, fails 16 s into the run
- **THEN** `affected` never starts, the summary lists it as `not run: cheap red in loop.rehearsal`, and the gate exits 1 within 60 s of that failure

#### Scenario: a slow red is not cheap {#testing/FR-1321/S2}
- **GIVEN** a step needing only `compile` that runs 90 s and then fails
- **WHEN** the gate goes on
- **THEN** `affected` runs and the gate reports every failure as under `testing/FR-1238`

#### Scenario: a red that needs more is not cheap {#testing/FR-1321/S3}
- **GIVEN** a step that needs `compile` and `deps.sync` and fails at 20 s
- **WHEN** the gate goes on
- **THEN** it stops nothing under this rule

#### Scenario: the whole run on request {#testing/FR-1321/S4}
- **GIVEN** the run of S1 started as `mix prepush --all`
- **WHEN** `loop.rehearsal` fails at 16 s
- **THEN** `affected` starts and every step reports

### Requirement: `testing/FR-1322` - the summary prints the error a failed step returned

For each failed step the summary row SHALL print the error text the step
returned, as well as its fix hint, and the gate SHALL print a closing block
after the summary that repeats each failed step's name and error text. Error
text over 20 lines SHALL print its first 20 lines and the count of lines
left out, and name the file of `testing/FR-1323`. A step that returned no
text SHALL print its fix hint alone, as today.

#### Scenario: the changes that need a rehearsal are named {#testing/FR-1322/S1}
- **GIVEN** a `loop.rehearsal` step returning `{:error, "no rehearsal for: a, b, c"}` with the fix hint `mix lagrange.loop rehearse CHANGE`
- **WHEN** the gate ends
- **THEN** the summary row holds `no rehearsal for: a, b, c` and the hint, and the closing block repeats both

#### Scenario: long text is bounded {#testing/FR-1322/S2}
- **GIVEN** a failed step whose error text has 150 lines
- **WHEN** the gate ends
- **THEN** the summary holds its first 20 lines, `130 more lines in` and the path of `testing/FR-1323`

#### Scenario: no text, the hint alone {#testing/FR-1322/S3}
- **GIVEN** a failed step that returned no text and has a fix hint
- **WHEN** the gate ends
- **THEN** the summary row holds the hint and no empty error line

### Requirement: `testing/FR-1323` - each failed step's full output is kept in a file

A `prepush` run SHALL write the full output and returned error text of each
failed step to `_build/gatehouse/prepush-steps/<run id>/<step>.log`, and the
summary row of the step SHALL name that path. A step that passed SHALL
write no file. The files of a run SHALL be removed when more than 20 runs
hold them, oldest first, and SHALL NOT enter the commit or the tree hash.

#### Scenario: the log of a failed step {#testing/FR-1323/S1}
- **GIVEN** a prepush in which `text` fails with 300 lines of output
- **WHEN** the gate ends
- **THEN** `_build/gatehouse/prepush-steps/<run id>/text.log` holds all 300 lines and the `text` summary row names its path

#### Scenario: a passed step leaves nothing {#testing/FR-1323/S2}
- **GIVEN** a green prepush
- **WHEN** it ends
- **THEN** no step log file exists for its run

#### Scenario: old runs are pruned {#testing/FR-1323/S3}
- **GIVEN** 20 earlier runs holding step logs
- **WHEN** a 21st run with a failed step ends
- **THEN** the directory of the oldest run is gone and 20 directories remain
