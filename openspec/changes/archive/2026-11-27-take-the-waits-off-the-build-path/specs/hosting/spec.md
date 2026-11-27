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

### Requirement: `sandbox/FR-323` — a queued start nobody asked for again is withdrawn

A record that has been `starting` for longer than a configured bound (15 minutes by default) SHALL be set `stopped` with the reason `start_withdrawn`, and its `AwaitCapacity` job, if any, SHALL be cancelled, when no request reached the record within that bound or no start job is queued, scheduled, running or retrying for it. `start_withdrawn` is not a failure and never the tenant's: a visitor's next request starts the record again (`sandbox/FR-313`). A record that a request reached within the bound keeps its place in the queue.

Evidence: Axonn production, 2026-11-19 10:37 UTC. 33 records were `starting`, each with a scheduled `AwaitCapacity` job and no placement: 27 development previews and 6 on-demand production applications, created between 2026-09-21 and 2026-11-17. Each wake rechecks all of them while 16 running applications hold the gateway.

#### Scenario: a start nobody waits for is withdrawn {#sandbox/FR-323/S1}

- **WHEN** a record has waited in `starting` for 20 minutes and no request reached it in the last 15
- **THEN** it reads `stopped` with `start_withdrawn`, its `AwaitCapacity` job is cancelled, and the next request to it queues a fresh start

#### Scenario: a start a visitor waits for stays queued {#sandbox/FR-323/S2}

- **WHEN** a record has waited in `starting` for 20 minutes and a request reached it 2 minutes ago
- **THEN** it stays `starting` and its job stays scheduled

#### Scenario: a start with no job is withdrawn {#sandbox/FR-323/S3}

- **WHEN** a record has been `starting` for 20 minutes and no job exists for it
- **THEN** it reads `stopped` with `start_withdrawn`
