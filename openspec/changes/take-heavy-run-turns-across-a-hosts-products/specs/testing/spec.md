## ADDED Requirements

### Requirement: `testing/FR-1231` - heavy runs take turns across a host's products when the host declares a bound

When `GATEHOUSE_HOST_HEAVY_RUNS` is set to a positive integer, a heavy run
(`testing/FR-935`) SHALL take one of that many host-wide seats after its
own turn and before its first step, whatever its product's lock port,
and the operating system SHALL free the seat when the process ends.
A waiting run SHALL print the label of each run that holds a host seat.
When the variable is unset, no host seat SHALL be taken.

#### Scenario: two products, one seat {#testing/FR-1231/S1}
- **GIVEN** `GATEHOUSE_HOST_HEAVY_RUNS=1` and two heavy runs with different `GATEHOUSE_HEAVY_PORT` values
- **WHEN** both start at the same moment
- **THEN** the second starts its first step only after the first has ended, and it printed the first run's label while it waited

#### Scenario: no bound declared {#testing/FR-1231/S2}
- **GIVEN** no `GATEHOUSE_HOST_HEAVY_RUNS` and the two runs of S1
- **WHEN** both start at the same moment
- **THEN** both run at once

#### Scenario: a holder that dies {#testing/FR-1231/S3}
- **GIVEN** the bound of S1 and a run killed while it holds the host seat
- **WHEN** another product's heavy run starts
- **THEN** it takes the seat at once
