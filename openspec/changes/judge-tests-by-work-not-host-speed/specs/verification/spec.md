## MODIFIED Requirements

### Requirement: `verification/FR-905` — precommit holds each step's memory to a baseline

The gate summary SHALL show each step's peak memory beside its time. A
step's peak SHALL be the largest heap that one process sharing the step's
group leader held right after a garbage collection, as the runtime's
system monitor reports it, so that the peak follows the step's work and
not the host's speed. When another process holds the node's system
monitor, the step SHALL fall back to sampling and its summary row SHALL
say `sampled`. When the monitor's holder does not answer a step within
5 s, the step SHALL keep its result and report the floor as its peak. A gate SHALL fail when a step's peak passes its baseline by
more than double plus 100 MB, naming the step, the peak and the baseline.
`mix gatehouse.memory --write` SHALL record the last run's peaks as the
baseline, keeping the rows of steps it did not run.

#### Scenario: a step past its baseline fails {#verification/FR-905/S1}
- **WHEN** a step's baseline is 50 MB and it peaks at 400 MB
- **THEN** the gate fails naming the step, its peak and its baseline

#### Scenario: --write keeps the rows it did not measure {#verification/FR-905/S2}
- **WHEN** the last run measured one step and the baseline holds two
- **THEN** `--write` updates the measured row and keeps the other

#### Scenario: a slow run reports the same peak {#verification/FR-905/S3}
- **GIVEN** a step that holds 30 MB of live data while it allocates 300 MB of short-lived terms
- **WHEN** it runs once at full speed and once with a pause after every allocation
- **THEN** both runs report peaks within 1 MB of each other, and neither is below 30 MB

#### Scenario: a late heap figure keeps the step's result {#verification/FR-905/S4}
- **GIVEN** the process holding the system monitor does not answer
- **WHEN** a sampled step runs
- **THEN** the step returns its value with the floor as its peak, and does not exit
