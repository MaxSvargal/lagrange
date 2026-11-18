## ADDED Requirements

### Requirement: `sandbox/FR-313` — sandbox starts are admitted a few at a time, and a busy host never fails a visitor's start

A node SHALL run at most a configured number (3 by default) of sandbox and application starts from its cold-start, capacity-wait, gateway-loss restart, application start and application restart jobs at once. A start over that number SHALL wait and stay queued, never fail. A waiting start with a lower priority number SHALL run first, a job's priority number falling by one for each minute since it was queued, and an application start SHALL run before a sandbox start of the same priority. A slot that frees SHALL go to a waiting start as soon as memory allows. When a memory floor is configured, a start SHALL wait while the host's available memory is under it, until its job was queued 5 minutes ago; then it SHALL start, and that SHALL be emitted and logged. Each start that waits SHALL be emitted as a telemetry event, and a log line SHALL mark when starts begin to wait. A visitor's start that fails by a host cause SHALL be recorded `starting` again with the failure cleared and retried with backoff, and only its last attempt SHALL leave it `failed`; a failure by the tenant's cause, and any start that is neither a visitor's nor owed, SHALL end at once.

#### Scenario: a start over the bound waits for a slot {#sandbox/FR-313/S1}

- **GIVEN** a bound of one and a start running
- **WHEN** another start arrives
- **THEN** it waits, and runs once the first ends

#### Scenario: a visitor's start goes first {#sandbox/FR-313/S2}

- **GIVEN** a bound of one, a start running, and a boot recovery's sandbox start, a visitor's sandbox start and a visitor's application start waiting, in that order
- **WHEN** the running start ends
- **THEN** the visitor's application start runs, then the visitor's sandbox start, then the boot recovery's
- **AND** a boot recovery's start queued 3 minutes ago runs before a visitor's queued now

#### Scenario: a start still waiting stays queued and is reported {#sandbox/FR-313/S3}

- **WHEN** a start waits past the gate's wait
- **THEN** its job snoozes rather than fails
- **AND** a `queued` telemetry event and a log line name its kind, its priority and the gate's counts
- **AND** a slot freed while memory was short goes to a waiting start once memory returns, before that start's wait ends

#### Scenario: a start waits while memory is short {#sandbox/FR-313/S4}

- **GIVEN** a memory floor of 2,048 MB and 512 MB available
- **WHEN** a start arrives with a slot free
- **THEN** its job snoozes, and the log names the available memory and the floor
- **AND** a start whose job was queued 5 minutes ago starts, and a `floor_passed` telemetry event and a log line say so

#### Scenario: a visitor's start that fails for the host is retried {#sandbox/FR-313/S5}

- **WHEN** a visitor's start fails with `:mechanism_error` before its last attempt
- **THEN** the sandbox reads `starting` with no failure reason and the job is retried
- **AND** a retry that succeeds leaves it `running`, and a failure on the last attempt leaves it `failed`
- **AND** a failure by the tenant's cause, or a warm start's failure, leaves it `failed` at once
- **AND** an owed relaunch requested beside a visitor's start keeps its own 20 attempts
