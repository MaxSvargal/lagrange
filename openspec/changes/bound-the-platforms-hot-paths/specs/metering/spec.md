## ADDED Requirements

### Requirement: `metering/FR-039` — one model call makes one metering insert

The units of one model call SHALL be enqueued in one insert, and a unit that cannot be enqueued SHALL still become its own accounting gap.

#### Scenario: a call with five units {#metering/FR-039/S1}
- **WHEN** a model call reports requests, input, output, cached and cache-creation tokens
- **THEN** one insert enqueues five jobs, and running the call's identity twice writes each unit once

#### Scenario: the insert is refused {#metering/FR-039/S2}
- **WHEN** the insert fails
- **THEN** each of the five units is recorded as a gap, and the call's result is unchanged
