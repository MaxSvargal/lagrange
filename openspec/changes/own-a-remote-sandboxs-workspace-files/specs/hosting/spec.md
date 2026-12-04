## MODIFIED Requirements

### Requirement: `sandbox/FR-339` — a remote gateway runs its own gateway over the platform's workspace

A remote gateway host SHALL run the ex_sandbox gateway release the platform
locks, as its gateway account, with the platform's workspace root bound at
the same path into that unit alone. The workspace SHALL reach it over the
private link only, exported to that host's link address alone, every request
acting as the uid that made it, root squashed. The gateway account's
subordinate id range SHALL equal the platform account's, and no other
account on the gateway host SHALL hold ids in it. The platform host's own
gateway unit SHALL bind nothing.

#### Scenario: the remote unit binds the workspace, the platform's binds nothing {#sandbox/FR-339/S1}
- **GIVEN** the gateway unit rendered for the platform host and for a remote gateway account `acme-gw`
- **WHEN** each unit is read
- **THEN** the remote one runs as `acme-gw`, binds the mounted export at `/var/lib/acme/tenants` and requires that mount
- **AND** the platform one runs as `acme` and binds nothing

## ADDED Requirements

### Requirement: `sandbox/FR-345` — a remote sandbox owns its workspace files

A sandbox placed on a remote gateway SHALL read and write its workspace as
its own uid, as it does on the platform host. Its workspace SHALL be handed
off on the platform host before the remote gateway provisions, starts or
runs a command in it, and the remote gateway SHALL not hand it off again. A
remote gateway SHALL take no placement until a probe sandbox on it copies a
file with `File.cp/2` and reads a 0600 env file in its workspace; a gateway
that fails the probe SHALL be marked unavailable with reason `probe_failed`.

#### Scenario: the remote unit leaves the hand-off to the platform host {#sandbox/FR-345/S1}
- **GIVEN** the gateway unit rendered for the platform host and for a remote gateway account `acme-gw`
- **WHEN** each unit is read
- **THEN** the remote one sets `EX_SANDBOX_WORKSPACE_HANDOFF=elsewhere`
- **AND** the platform one does not

#### Scenario: a gateway that fails its workspace probe takes no placement {#sandbox/FR-345/S2}
- **GIVEN** a remote gateway whose link answered `hello` and whose workspace probe fails
- **WHEN** the answer is handled
- **THEN** the gateway is unavailable with reason `probe_failed` and is not ready for placements
