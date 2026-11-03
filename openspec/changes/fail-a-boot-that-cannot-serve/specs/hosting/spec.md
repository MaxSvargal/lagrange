## ADDED Requirements

### Requirement: `sandbox/FR-302` — a dependency whose lock entry moved is rebuilt at the application's start

When a workspace's lock names a different version of a dependency than the
workspace last compiled, the application's start SHALL rebuild that
dependency, with the prebuilt dependency set present. Taking files from
the prebuilt set SHALL NOT make the workspace's older build pass as one
compiled from the current lock.

#### Scenario: a dependency whose lock entry moved rebuilds at the start {#sandbox/FR-302/S1}

- **WHEN** a workspace compiled a dependency at one version, its lock then moved to another version, and the prebuilt set holds a build of the new version
- **THEN** the application's start compiles
- **AND** the dependency it built is the version the lock names

#### Scenario: a build already merged with the prebuilt one rebuilds at the start {#sandbox/FR-302/S2}

- **WHEN** an earlier start merged the prebuilt build's files into that workspace's older build
- **THEN** the application's start compiles
- **AND** the dependency it built is the version the lock names
