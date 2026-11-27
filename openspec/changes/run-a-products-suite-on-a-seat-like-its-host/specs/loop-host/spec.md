## ADDED Requirements

### Requirement: `deployment/FR-551` - a loop row installs the host tools its suite reads

A loop repository row's `packages:` SHALL be installed on the host by the loop play, the way a registered manifest's `packages:` are.

#### Scenario: a product's media tools are on the seat {#deployment/FR-551/S1}
- **GIVEN** a loop row with `packages: [ffmpeg]` on a host without ffmpeg
- **WHEN** the operator converges the host
- **THEN** `ffmpeg` and `ffprobe` are on the loop account's PATH

### Requirement: `deployment/FR-552` - a loop row can delegate a cgroup to its seats

A row with `cgroup: true` SHALL start its seat units with `Delegate=yes` and put the delegated subtree's path in the gate's environment under the row's `cgroup_env` name.

#### Scenario: a confined command runs on a seat {#deployment/FR-552/S1}
- **GIVEN** a loop row with `cgroup: true` and `cgroup_env: REELSBERRY_CGROUP_BASE`
- **WHEN** a lane-gate seat runs that product's prepush
- **THEN** the gate's environment names a writable cgroup v2 subtree in `REELSBERRY_CGROUP_BASE`

### Requirement: `deployment/FR-553` - seats run with the groups the converge gave their owner

When a converge adds the loop owner to a group, it SHALL restart the owner's user manager once none of the owner's seat or loop units run, and the read-back SHALL fail while the manager lacks a group the account has.

#### Scenario: a group added after the manager started {#deployment/FR-553/S1}
- **GIVEN** a loop owner whose user manager started before the converge added it to `loopers`
- **WHEN** the converge finishes with no seat unit running
- **THEN** a new seat unit can write under `/srv/git/<repo>.passes`
