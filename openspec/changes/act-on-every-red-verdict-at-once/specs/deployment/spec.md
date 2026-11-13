## ADDED Requirements

### Requirement: `deployment/FR-359` - one verdict stream per loop host

Every finished run of a host gate (`lagrange-prepush`, each tier of
`lagrange-green`, a host rehearsal run, `lagrange-serve`, and a loop unit
that exits with a failure) SHALL append exactly one row to the host's
verdict stream, naming its id, repository, gate, commit, base commit, status
(`green`, `red`, `cancelled` or `lost`), failed steps, exit code, log path,
start and end times and the host load at the end. A row's id SHALL be the
gate, commit and run, and a second row with the same id SHALL be dropped.
A run that started and never wrote its row SHALL be written as `lost` at the
next boot of the host. `lagrange-verdicts --follow` SHALL print every row as
it lands, beginning at a given row id, so a reader that reconnects misses
none.

#### Scenario: a red prepush is a row {#deployment/FR-359/S1}
- **GIVEN** a `lagrange-prepush` run of commit C that fails in steps `affected` and `canary`
- **WHEN** the run ends
- **THEN** the stream holds one row for C with status `red`, both failed steps, the exit code, the log path and the load at the end, and `lagrange-verdicts --follow` prints it at once

#### Scenario: the nightly full tier is a row {#deployment/FR-359/S2}
- **GIVEN** the nightly `lagrange-green` run of the mirror's main whose full tier fails in a Molecule scenario
- **WHEN** the run ends
- **THEN** the stream holds a `red` row for gate `green-full` naming the failed scenario, besides the `lagrange-green-failed` marker it writes today

#### Scenario: two writers at once {#deployment/FR-359/S3}
- **GIVEN** a prepush and a `lagrange-serve` run that end in the same second, and the prepush writer retried once
- **WHEN** a reader reads the stream
- **THEN** each row is whole, the prepush row appears once, and both runs are present

#### Scenario: a reboot mid-run {#deployment/FR-359/S4}
- **GIVEN** a prepush unit that started and the host rebooted before it ended
- **WHEN** the host boots
- **THEN** the stream holds a `lost` row for that run naming the boot, and no other row claims it ended

#### Scenario: a reader resumes {#deployment/FR-359/S5}
- **GIVEN** a reader that printed rows up to id R and stopped, and two rows written since
- **WHEN** it runs `lagrange-verdicts --follow --after R`
- **THEN** it prints the two rows and then waits for the next one
