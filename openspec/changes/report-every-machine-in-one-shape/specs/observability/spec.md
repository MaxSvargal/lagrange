## ADDED Requirements

### Requirement: `observability/FR-023` - every machine record is a metric, an event or a state, with the same dimensions

The platform SHALL keep every record it receives about a machine, a loop, a gate or a change as exactly one of three kinds: a metric (a named number at an instant), an event (a fact that happened, never updated) or a state (the current value of a named subject, replaced by the next). Each record SHALL carry the dimensions `source`, `repo`, `person`, `account`, `change`, `task` and `lane`, null when unknown. A metric of a host, a process or a database SHALL carry its OpenTelemetry semantic-convention name and UCUM unit; any other metric's name SHALL start with `lagrange.`. An event SHALL carry the envelope of `verification/FR-1127`.

#### Scenario: a host metric keeps its standard name {#observability/FR-023/S1}
- **GIVEN** an enrolled source that sends `system.cpu.utilization` with unit `1` and `system.filesystem.usage` with unit `By`
- **WHEN** both are received
- **THEN** each is kept as a metric under its received name and unit, with the source's id as `source` and every other dimension null

#### Scenario: a name outside both namespaces is kept and flagged {#observability/FR-023/S2}
- **GIVEN** a batch with the metric `cpu_pct`
- **WHEN** it is received
- **THEN** the metric is kept, and the source's `lagrange.ingest.unnamed` count rises by one

#### Scenario: a gate verdict is an event in the shared envelope {#observability/FR-023/S3}
- **GIVEN** a `verdict` row of `gatehouse/events.jsonl` with `repo`, `lane`, `change` and `sha`
- **WHEN** the agent forwards it
- **THEN** it is kept once as an event whose envelope fields equal the row's

### Requirement: `observability/FR-024` - every machine the platform already knows is a source, enrolled without a person, and writes with its own token

The platform SHALL enroll a source on its own when it learns of a machine: a host when converge installs its roles, and an orchestrator's machine when the orchestrator connects to a loop host. Enrolling a machine already enrolled SHALL keep its source and token. The token SHALL reach the machine through that same step and SHALL never be shown on a page or a command's output; only its hash SHALL be kept. A token SHALL authorize writing that source's records and nothing else. A host removed from the converged inventory SHALL have its source revoked, and a revoked token SHALL be refused. A source SHALL read as `offline` once three of its intervals pass with no batch received.

#### Scenario: a token writes only its own source {#observability/FR-024/S1}
- **GIVEN** sources A and B, each with its token
- **WHEN** A's token sends a batch that names B as its source, and then calls any read
- **THEN** the batch is kept as A's, and the read is refused

#### Scenario: converge enrolls a host once and a removed host is refused {#observability/FR-024/S2}
- **GIVEN** host `dev1` in the inventory
- **WHEN** converge runs twice, then `dev1` is removed from the inventory, converge runs again, and `dev1`'s agent sends a batch
- **THEN** one source `dev1` existed after both first runs with the same token, the batch is refused with 401, and nothing of it is kept

#### Scenario: silence turns a source offline {#observability/FR-024/S3}
- **GIVEN** a source with a 10 s interval whose last batch arrived at 12:00:00
- **WHEN** its status is read at 12:00:25 and at 12:00:31
- **THEN** it reads `online` the first time and `offline` the second

### Requirement: `observability/FR-015` - the ingest takes OTLP over HTTP once per batch and refuses none for its content

The platform SHALL accept OpenTelemetry metrics and logs encoded as OTLP/HTTP JSON from an enrolled source. A batch SHALL be kept at most once per source and sequence number, and a repeat SHALL answer as accepted. An attribute outside the platform's allowlist and a log body that is free text SHALL be dropped and counted on the source, and the rest of the batch SHALL be kept. A batch SHALL be refused only for a missing or revoked token, or for being larger than the configured limit.

#### Scenario: a repeated batch is kept once {#observability/FR-015/S1}
- **WHEN** a source sends the batch with sequence 41 twice
- **THEN** both answers are 200 and its records are kept once

#### Scenario: a path attribute is dropped, not refused {#observability/FR-015/S2}
- **GIVEN** a batch whose metric carries `process.executable.path` and `host.name`
- **WHEN** it is received
- **THEN** the metric is kept with `host.name` only, and the source's `lagrange.ingest.dropped_attributes` count rises by one

#### Scenario: an oversized batch is refused with its limit {#observability/FR-015/S3}
- **WHEN** a source sends a batch larger than the configured limit
- **THEN** the answer is 413 naming the limit, and the source is not marked offline

### Requirement: `observability/FR-016` - one agent per machine samples the host and forwards the gate events

`mix lagrange.observe.agent` SHALL send, on every interval (10 s by default), the host's CPU utilization, load average over its core count, memory in use and available, the usage of each configured filesystem and, where it runs in a BEAM node, that node's run queue, on Linux and on macOS. It SHALL forward each new row of the repository's `gatehouse/events.jsonl` as an OTLP log record. While the platform is unreachable it SHALL keep unsent batches on disk up to a bounded size, dropping the oldest past it, and SHALL send them oldest first once it is reachable.

#### Scenario: the agent reports a macOS host {#observability/FR-016/S1}
- **GIVEN** the agent on macOS with one configured filesystem `/`
- **WHEN** one interval passes
- **THEN** one batch holds `system.cpu.utilization`, `system.cpu.load_average.1m` divided by the core count, `system.memory.usage` and `system.filesystem.usage` for `/`

#### Scenario: an outage is sent after it ends, in order {#observability/FR-016/S2}
- **GIVEN** the platform unreachable for 6 intervals and a buffer that holds 4 batches
- **WHEN** it becomes reachable
- **THEN** the agent sends the last 4 batches oldest first and records one `lagrange.agent.dropped_batches` of 2

#### Scenario: a forwarded event is not sent twice {#observability/FR-016/S3}
- **GIVEN** 3 rows forwarded from `gatehouse/events.jsonl`
- **WHEN** the agent restarts and a fourth row is appended
- **THEN** only the fourth row is sent
