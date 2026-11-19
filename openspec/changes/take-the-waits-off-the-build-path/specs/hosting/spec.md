## ADDED Requirements

### Requirement: `sandbox/FR-321` — a publish that finds no room waits for it

When a deployment's build phase cannot get a sandbox because the host has no room (`no_capacity`), the deployment SHALL enter the `awaiting_capacity` phase, record when it entered it (`sandbox/FR-257`), and retry until room appears or a configured deadline passes (30 minutes by default). When room appears, it SHALL go on from its build phase. When the deadline passes, it SHALL fail with `no_capacity`. A cancel SHALL end it with `cancelled`. In every case the version that was serving SHALL keep serving. Any other reason a sandbox is unavailable SHALL fail the deployment as before.

Evidence: Axonn production deployment `01a1f330`, 2026-11-19, rolled back in its build phase with `sandbox_unavailable no_capacity`.

#### Scenario: room appears, the publish goes on {#sandbox/FR-321/S1}

- **WHEN** the build finds no room, and room appears 4 minutes later
- **THEN** the deployment records `awaiting_capacity` for those 4 minutes and then completes

#### Scenario: no room by the deadline {#sandbox/FR-321/S2}

- **WHEN** no room appears before the deadline
- **THEN** the deployment fails with `no_capacity`, and the serving version still answers

#### Scenario: a cancelled wait {#sandbox/FR-321/S3}

- **WHEN** the deployment is cancelled while it is in `awaiting_capacity`
- **THEN** it ends with `cancelled`, and no retry runs after it

### Requirement: `sandbox/FR-322` — a browser sandbox reserves what it uses

A sandbox with no environment, such as a browser, SHALL reserve its measured amount by the same rule as every sandbox: the p95 of its readings ×1.25, with the floor and its cap. With no readings, it SHALL reserve its cap.

Evidence: Axonn production, 2026-11-19. A capture asked for its cap of 3072 MB on a gateway with 185 MB free, and waited 15 minutes.

#### Scenario: a browser with readings reserves its p95 {#sandbox/FR-322/S1}

- **WHEN** a browser's p95 reading is 600 MB and its cap is 3072 MB
- **THEN** its admission reserves 750 MB

#### Scenario: a browser without readings reserves its cap {#sandbox/FR-322/S2}

- **WHEN** a browser has no readings
- **THEN** its admission reserves its cap

### Requirement: `sandbox/FR-323` — a record whose start was lost is released

A record that has been `starting` for longer than a configured bound (15 minutes by default), with no start job queued, scheduled, running or retrying for it, SHALL be marked `failed` with the reason `start_lost`, and its placement SHALL be released in the same transaction. `start_lost` is a host cause: a visitor's next request starts the record again (`sandbox/FR-313`).

Evidence: Axonn production, 2026-11-19. 36 records were `starting` with no job, 7 of them since 2026-11-18.

#### Scenario: a lost start is released {#sandbox/FR-323/S1}

- **WHEN** a record has been `starting` for 20 minutes and no job exists for it
- **THEN** it reads `failed` with `start_lost`, and its gateway's reserved memory drops by its placement

#### Scenario: a queued start is left alone {#sandbox/FR-323/S2}

- **WHEN** a record has been `starting` for 20 minutes and its start job is `scheduled`
- **THEN** it stays `starting`
