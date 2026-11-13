## ADDED Requirements

### Requirement: `testing/FR-1278` - a gate ended by SIGTERM does not exit 0

A gate run that receives SIGTERM, while waiting for a seat or while running a
step, SHALL release what it holds, say in which phase it was ended, and exit
with status 143. It SHALL NOT exit 0 unless every step it was asked to run
passed.

#### Scenario: terminated while waiting {#testing/FR-1278/S1}
- **GIVEN** a seat held by another run and a gate run waiting for it
- **WHEN** the waiting run receives SIGTERM
- **THEN** it exits 143, runs no step and prints that it was terminated while waiting

#### Scenario: terminated while running {#testing/FR-1278/S2}
- **GIVEN** a gate run in a step that sleeps
- **WHEN** it receives SIGTERM
- **THEN** it exits 143 and its seat is free within five seconds
