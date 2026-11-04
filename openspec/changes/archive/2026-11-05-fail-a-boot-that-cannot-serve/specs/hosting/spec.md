## ADDED Requirements

### Requirement: `sandbox/FR-303` — a dependency whose lock entry moved is rebuilt at the application's start

When a workspace's lock names a different version of a dependency than the
workspace last compiled, the application's start SHALL rebuild that
dependency, with the prebuilt dependency set present. Taking files from
the prebuilt set SHALL NOT make the workspace's older build pass as one
compiled from the current lock.

#### Scenario: a dependency whose lock entry moved rebuilds at the start {#sandbox/FR-303/S1}

- **WHEN** a workspace compiled a dependency at one version, its lock then moved to another version, and the prebuilt set holds a build of the new version
- **THEN** the application's start compiles
- **AND** the dependency it built is the version the lock names

#### Scenario: a build already merged with the prebuilt one rebuilds at the start {#sandbox/FR-303/S2}

- **WHEN** an earlier start merged the prebuilt build's files into that workspace's older build
- **THEN** the application's start compiles
- **AND** the dependency it built is the version the lock names

#### Scenario: a parent of a dependency fetched under an unchanged lock compiles against it {#sandbox/FR-303/S3}

- **WHEN** a workspace's lock already names a dependency's new version while the workspace holds the old one, and another dependency uses a macro of it
- **THEN** the application's start compiles
- **AND** the other dependency's compiled code holds the new version's expansion

### Requirement: `sandbox/FR-304` — an application that exits or never answers settles its sandbox as failed for the tenant

When a sandbox's application exits after the platform started it, or does
not answer on the address the edge dials before the start's deadline, the
platform SHALL record the sandbox `failed` with a cause the tenant owns,
not one the host owns, and SHALL record the end of the application's log
beside it. The gateway's report SHALL name that sandbox a fault while its
compute still runs. The platform SHALL NOT start that application again
until something moves the sandbox out of `failed`.

#### Scenario: an application that exits after its start settles failed with its log {#sandbox/FR-304/S1}

- **WHEN** a visitor's wake starts a running sandbox's application and the application process exits
- **THEN** the sandbox is recorded `failed` with a cause that is not a host cause
- **AND** its failure detail says the application exited and holds the end of the application's log

#### Scenario: an application that never answers settles failed with its log {#sandbox/FR-304/S2}

- **WHEN** a restart starts an application that keeps running and does not answer before the deadline
- **THEN** the sandbox is recorded `failed` with a cause that is not a host cause
- **AND** its failure detail says the application did not answer and holds the end of the application's log

#### Scenario: the gateway reports a settled application failure as a fault {#sandbox/FR-304/S3}

- **WHEN** the gateway reports on an environment whose sandbox settled `failed` this way while its compute runs
- **THEN** the report's state is `failed`

#### Scenario: a settled application failure is not started again {#sandbox/FR-304/S4}

- **WHEN** a restart is due for a sandbox that settled `failed` this way
- **THEN** nothing runs in the sandbox
- **AND** the sandbox stays `failed`

#### Scenario: one poll that finds nothing running does not settle a start failed {#sandbox/FR-304/S5}

- **WHEN** one poll during the start's hold finds no application process and the next finds the application answering
- **THEN** the start succeeds
- **AND** the sandbox stays `running`
