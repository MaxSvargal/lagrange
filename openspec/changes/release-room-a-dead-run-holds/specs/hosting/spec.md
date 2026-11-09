## ADDED Requirements

### Requirement: `sandbox/FR-307` — a placement whose holder is gone gives its room back

The platform SHALL release, within one reconciliation interval, every active placement whose sandbox record is missing or settled, whichever mechanism launched it. A placement with no sandbox record SHALL be released once its holder has not renewed it for the lease period. The release SHALL run on every reconciliation, including one where a mechanism cannot be listed, and on every platform boot. A placement whose record is live SHALL be kept.

#### Scenario: a failed record's placement {#sandbox/FR-307/S1}
- **GIVEN** an active placement of 768 MB whose sandbox record reads `failed`
- **WHEN** the sweep runs
- **THEN** the placement is inactive and its gateway reserves 768 MB less

#### Scenario: a run whose holder died without releasing {#sandbox/FR-307/S2}
- **GIVEN** an active placement with no sandbox record, last renewed longer ago than the lease period
- **WHEN** the sweep runs
- **THEN** the placement is released

#### Scenario: a renewed run is kept {#sandbox/FR-307/S3}
- **GIVEN** a browser run admitted and alive past several lease periods
- **WHEN** the sweep runs
- **THEN** its placement is still active

#### Scenario: a mechanism that does not place {#sandbox/FR-307/S4}
- **GIVEN** a placement made under the BEAM mechanism, and a platform configured with a mechanism that does not place, whose record now reads `stopped`
- **WHEN** the platform boots, and when `release/3` is called for it
- **THEN** the placement is released

#### Scenario: a live sandbox survives a platform boot {#sandbox/FR-307/S5}
- **GIVEN** a gateway-launched sandbox whose record reads `running` and whose placement is active
- **WHEN** the platform boots with a mechanism that does not place
- **THEN** its placement is still active

#### Scenario: reconciliation that cannot list {#sandbox/FR-307/S6}
- **GIVEN** a mechanism whose listing raises, and a placement whose record reads `failed`
- **WHEN** reconciliation runs
- **THEN** the placement is released

### Requirement: `sandbox/FR-308` — a run refused for room first frees dead holders and names the living ones

An admission that finds no room SHALL release dead placements before waiting. A refusal SHALL log the gateway, the memory asked for, and how many placements hold how much of it since when.

#### Scenario: room held by a dead run {#sandbox/FR-308/S1}
- **GIVEN** a local gateway whose free memory is below a run's need only because of an expired run-backed placement
- **WHEN** the run is admitted
- **THEN** it is placed without waiting for the next reconciliation

#### Scenario: a refusal names the holders {#sandbox/FR-308/S2}
- **GIVEN** a local gateway full of live placements
- **WHEN** an admission's wait ends without room
- **THEN** it answers `{:error, :no_capacity}` and a warning names the gateway, the MB asked, the count and MB of active placements, and the oldest placement's time

### Requirement: `sandbox/FR-309` — a gateway's reserved memory equals its live placements

Each reconciliation SHALL set a gateway's reserved memory to the sum of its active placements, under the gateway's row lock, and SHALL log the difference when it corrects one.

#### Scenario: a counter that drifted {#sandbox/FR-309/S1}
- **GIVEN** a gateway reserving 3828 MB with active placements summing to 1536 MB
- **WHEN** reconciliation runs
- **THEN** the gateway reserves 1536 MB and a warning names the 2292 MB corrected
