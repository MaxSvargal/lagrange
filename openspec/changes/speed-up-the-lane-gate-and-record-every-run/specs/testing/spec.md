## ADDED Requirements

### Requirement: `testing/FR-9173` - a step silent past its silence is stopped and red with its name

While a gate runs, a step that has printed nothing for `GATEHOUSE_STEP_SILENT_S` seconds (default 900; 0 never), counted from its last output line or its start, SHALL be stopped with its processes and land `:failed` with the message `STEP printed nothing for N s, past its silence of S s (GATEHOUSE_STEP_SILENT_S); stopped`, so the gate goes on to its verdict instead of waiting on the run's wall time.

#### Scenario: a silent step is stopped red {#testing/FR-9173/S1}
- **GIVEN** a step that waits 60 s printing nothing and a silence of 0.6 s
- **WHEN** the gate runs
- **THEN** the step's process is gone, its result is failed with the message naming it, and the other step passes

#### Scenario: a printing step runs to its end {#testing/FR-9173/S2}
- **GIVEN** a step that prints every 0.2 s for 1.2 s and a silence of 0.6 s
- **WHEN** the gate runs
- **THEN** the step passes

### Requirement: `testing/FR-9174` - a precommit can stop at its first red

Under `GATEHOUSE_PRECOMMIT_FIRST_RED=1` every step of a precommit SHALL be its cheap stage (`testing/FR-1308`), so under `GATEHOUSE_KEEP_GOING=0` the first failed step starts no further step, each left `not run: cheap red in STEP`. Without the switch a precommit SHALL have no cheap stage and go on past its reds.

#### Scenario: the first red starts no later step {#testing/FR-9174/S1}
- **GIVEN** `GATEHOUSE_PRECOMMIT_FIRST_RED=1`, `GATEHOUSE_KEEP_GOING=0` and a red step before another
- **WHEN** the precommit runs
- **THEN** the later step is blocked by the red one, kind `cheap_red`

#### Scenario: without the switch nothing changes {#testing/FR-9174/S2}
- **WHEN** a precommit's stage is read without the switch
- **THEN** it is empty
