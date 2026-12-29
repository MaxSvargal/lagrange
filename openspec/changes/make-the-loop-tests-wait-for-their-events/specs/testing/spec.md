## ADDED Requirements

### Requirement: `testing/FR-12276` - a loop test waits for its event, not for a time

A test of a turn's start, of a turn that must not start or of a unit's stop SHALL wait for that event, or for the end of the process that would give it, bounded by the test's own timeout alone. A test that reads a host profile SHALL name its database, so that no test probes another server or starts one.

#### Scenario: a turn that must not start {#testing/FR-12276/S1}
- **GIVEN** a turn that waits for a slot of a full or paused provider
- **WHEN** the test asks whether it starts
- **THEN** the answer is read after the turn has looked for a slot again, and a turn that ended fails the test with its reason

#### Scenario: a host with no database server and no Docker {#testing/FR-12276/S2}
- **GIVEN** a seat where `localhost` holds no loop database and Docker does not answer
- **WHEN** the parity scenario runs `setup`
- **THEN** it uses the run's own database and passes
