## ADDED Requirements

### Requirement: `agents/FR-1950` - a stage is not continued while its app is down

The engine SHALL NOT continue a stage while the configured continuation
probe reports the run's application down, and SHALL space continuations
by a delay that doubles from the configured first delay up to the
configured cap.

#### Scenario: the probe reports the app down {#agents/FR-1950/S1}
- **WHEN** a stage ends out of room with continuations left and the configured probe returns true for its run
- **THEN** the stage settles on its result and its continuation count does not grow

#### Scenario: continuations back off {#agents/FR-1950/S2}
- **WHEN** a stage is continued three times with a first delay of 10 ms and a cap of 25 ms
- **THEN** the delays before the continuations are 10, 20 and 25 ms

#### Scenario: no probe configured {#agents/FR-1950/S3}
- **WHEN** no probe is configured and a stage ends out of room with continuations left
- **THEN** it is continued at once, as before
