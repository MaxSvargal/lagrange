## ADDED Requirements

### Requirement: `deployment/FR-232` — the sandbox launch probe is the platform's

The probe unit a host runs before a release serves SHALL launch one sandbox
through a platform function, so a product ships no probe of its own. The
probe SHALL provision through the mechanism the platform would launch with,
read a value from inside the sandbox, destroy it and remove its storage. It
SHALL print `probe_sandbox: ok` with the sandbox's root on success, and
`probe_sandbox: FAILED` with the reason and halt non-zero on failure. A
product's `probe_sandbox/0` SHALL no longer be called.

#### Scenario: the probe unit runs the platform's probe {#deployment/FR-232/S1}

- **WHEN** the `builder_platform` role renders the probe unit
- **THEN** its command evaluates the platform's probe and names no product module

#### Scenario: a sandbox that boots passes the probe {#deployment/FR-232/S2}

- **WHEN** the mechanism provisions, answers the call and destroys the sandbox
- **THEN** the probe prints `probe_sandbox: ok` with the root it read and leaves no storage behind

#### Scenario: a sandbox that does not boot fails the probe {#deployment/FR-232/S3}

- **WHEN** the mechanism refuses to provision
- **THEN** the probe prints `probe_sandbox: FAILED` with the reason on standard error and halts non-zero

#### Scenario: the probe launches through the gateway when one is configured {#deployment/FR-232/S4}

- **WHEN** a gateway socket is configured
- **THEN** the probe provisions through the gateway client, and otherwise through the in-process mechanism

### Requirement: `deployment/FR-233` — the gateway step and the capability report ship with the platform

The gateway upgrade step of `deployment/FR-091` and the host capability
report of `deployment/FR-006` SHALL be platform tasks over the platform's
host scripts, so a product carries no deploy or probe script of its own.

#### Scenario: the platform's task switches the gateway {#deployment/FR-233/S1}

- **WHEN** an operator runs the platform's gateway task on a host whose last deploy locked a newer gateway
- **THEN** the task switches, restarts and probes the gateway under the deploy lock, and reports the relaunch count or records `degraded` as `deployment/FR-091` says

#### Scenario: the platform's task reports the host's capabilities {#deployment/FR-233/S2}

- **WHEN** an operator asks the platform's probe task for the host's capabilities
- **THEN** it prints each gating capability with its availability and the hardening tier, and exits non-zero when a gating one is missing
