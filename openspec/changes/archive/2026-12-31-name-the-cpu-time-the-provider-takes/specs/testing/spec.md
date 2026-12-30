## ADDED Requirements

### Requirement: `testing/FR-12272` - a gate's verdict row holds the CPU time the provider took

A row of the verdict record (`testing/FR-1033`) SHALL hold `steal`, the percent of the host's CPU ticks in the steal column of `/proc/stat` over the last ten minutes: since the kept reading nearest to ten minutes ago, from 1 to 20 minutes old. A gate run SHALL take a reading as it starts. Readings SHALL be kept for 24 hours; one of an earlier boot SHALL go. A row that names the `seat` the gate ran on, a host with no steal column and a host with no such reading SHALL leave `steal` out, and none of them SHALL fail the gate.

#### Scenario: the provider takes a third {#testing/FR-12272/S1}
- **GIVEN** a reading of ten minutes ago, since which 300 of 1000 ticks were stolen, and an older one
- **WHEN** a gate records its verdict
- **THEN** the row holds `steal` 30.0, and a row that names a seat holds none

#### Scenario: nothing to compare with {#testing/FR-12272/S2}
- **GIVEN** a reading of an hour ago alone, or a host with no steal column
- **WHEN** a gate records its verdict
- **THEN** the row holds no `steal`

#### Scenario: a restarted host {#testing/FR-12272/S3}
- **GIVEN** readings from before a restart and from the day before
- **WHEN** the next reading is taken
- **THEN** it is the only one kept
