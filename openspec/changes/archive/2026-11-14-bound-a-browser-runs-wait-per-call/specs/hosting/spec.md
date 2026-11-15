## ADDED Requirements

### Requirement: `sandbox/FR-310` — a caller that waits for a browser run's room names how long

A caller that opens a browser run SHALL be able to name the longest it waits for room on the host, and that wait SHALL replace the configured admission wait for that call only. A caller that names no wait SHALL wait as configured. A caller that names a wait SHALL NOT wait past what is left of its own budget.

#### Scenario: a caller's wait bounds the admission {#sandbox/FR-310/S1}

- **GIVEN** a configured admission wait of 15 minutes and a host with no room
- **WHEN** a caller asks for admission with a wait of 600 ms
- **THEN** the admission is refused after at least 600 ms and within seconds, not minutes

#### Scenario: a browser run passes its wait on, capped at its budget {#sandbox/FR-310/S2}

- **WHEN** a browser run is opened naming an admission wait
- **THEN** the admission is asked with that wait
- **AND** the render never passes a wait longer than what is left of its own budget
