## ADDED Requirements

### Requirement: `sandbox/FR-313` — sandbox starts are admitted a few at a time, and a busy host never fails a visitor's start

A node SHALL run at most a configured number (3 by default) of sandbox and application starts from its cold-start, capacity-wait, gateway-loss restart, application start and application restart jobs at once. A start over that number SHALL wait and stay queued, never fail. A waiting start with a lower priority number SHALL run first, and an application start SHALL run before a sandbox start of the same priority. When a memory floor is configured, a start SHALL wait while the host's available memory is under it. Each start that waits SHALL be emitted as a telemetry event and logged. A visitor's start that fails by a host cause SHALL be recorded `starting` again and retried with backoff, and only its last attempt SHALL leave it `failed`.

#### Scenario: a start over the bound waits for a slot {#sandbox/FR-313/S1}

- **GIVEN** a bound of one and a start running
- **WHEN** another start arrives
- **THEN** it waits, and runs once the first ends

#### Scenario: a visitor's start goes first {#sandbox/FR-313/S2}

- **GIVEN** a bound of one, a start running, and a boot recovery's sandbox start, a visitor's sandbox start and a visitor's application start waiting, in that order
- **WHEN** the running start ends
- **THEN** the visitor's application start runs, then the visitor's sandbox start, then the boot recovery's

#### Scenario: a start still waiting stays queued and is reported {#sandbox/FR-313/S3}

- **WHEN** a start waits past the gate's wait
- **THEN** its job snoozes rather than fails
- **AND** a `queued` telemetry event and a log line name its kind, its priority and the gate's counts

#### Scenario: a start waits while memory is short {#sandbox/FR-313/S4}

- **GIVEN** a memory floor of 2,048 MB and 512 MB available
- **WHEN** a start arrives with a slot free
- **THEN** its job snoozes, and the log names the available memory and the floor

#### Scenario: a visitor's start that fails for the host is retried {#sandbox/FR-313/S5}

- **WHEN** a visitor's start fails with `:mechanism_error` before its last attempt
- **THEN** the sandbox reads `starting` and the job is retried
- **AND** a retry that succeeds leaves it `running`, and a failure on the last attempt leaves it `failed`
