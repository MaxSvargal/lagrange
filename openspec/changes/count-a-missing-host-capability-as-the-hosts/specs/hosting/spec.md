## ADDED Requirements

### Requirement: `sandbox/FR-302` — a start refused for a host capability is the host's failure

A start or provision that the sandbox library refuses because the host lacks a capability the mechanism needs, or because no gateway has room, SHALL be recorded under a host cause, with the refusal's own words as its detail. Only a tenant over its own limit SHALL be recorded as the tenant's cap. A record an earlier release filed under the tenant's cap for a refused host capability SHALL be refiled under a host cause at the next boot, keeping its detail.

#### Scenario: a host capability that returns brings the sandbox back {#sandbox/FR-302/S1}

- **GIVEN** one sandbox whose start was refused because a host capability was unavailable, and one that failed over its own memory cap
- **WHEN** the capability is available again and the next repair pass runs
- **THEN** the pass starts the first sandbox again
- **AND** it does not start the second

#### Scenario: a refusal an earlier release misfiled is refiled at boot {#sandbox/FR-302/S2}

- **GIVEN** a `failed` record whose detail is a refused host capability and whose cause reads the tenant's cap
- **WHEN** the platform boots
- **THEN** the record reads a host cause with the same detail, and the repair passes start it again
- **AND** a record over its own cap still reads the tenant's cap
