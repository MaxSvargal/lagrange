## ADDED Requirements

### Requirement: `sandbox/FR-337` — a gateway-client sandbox is placed on a remote gateway first

A sandbox launched through a host's gateway SHALL be placed on an available
remote gateway whose link has answered, the one with the most free memory,
and on the platform host's own gateway only when no remote gateway has room
for it. When no gateway has room, idle sandboxes SHALL be stopped on the
remote gateways first, as `sandbox/FR-325` orders them, and on the platform
host only when that freed no room. A remote gateway whose link has not
answered SHALL take no placement. A sandbox running in the platform node's
own host SHALL be placed on the platform host's gateway only. Every request
about a sandbox SHALL reach the gateway its placement names.

#### Scenario: remote while it has room, then local {#sandbox/FR-337/S1}
- **GIVEN** a remote gateway with room for two sandboxes, its link answered, and a platform gateway with room for three
- **WHEN** three gateway-client sandboxes start
- **THEN** the first two are placed on the remote gateway and the third on the platform gateway

#### Scenario: eviction follows the same order {#sandbox/FR-337/S2}
- **GIVEN** both gateways full, the remote one of idle previews or of busy ones, the platform one of idle previews
- **WHEN** a gateway-client sandbox starts
- **THEN** with idle previews on the remote gateway, one of them is stopped and the start is placed there, and nothing on the platform gateway is stopped
- **AND** with only busy sandboxes on the remote gateway, an idle preview on the platform gateway is stopped and the start is placed there

#### Scenario: no placement before the link answers {#sandbox/FR-337/S3}
- **GIVEN** a remote gateway with room whose link has not answered
- **WHEN** a gateway-client sandbox starts
- **THEN** it is placed on the platform gateway

### Requirement: `sandbox/FR-338` — a remote sandbox's service answers at its gateway's link address

The address the platform records and routes to for a sandbox placed on a
remote gateway SHALL name that gateway's address on the private link in
place of loopback, with the same port. The gateway host SHALL forward those
ports from the link to its loopback, for the platform's link addresses only.

#### Scenario: the address names the link {#sandbox/FR-338/S1}
- **GIVEN** a sandbox placed on the remote gateway reached at `acme-gw@10.77.0.2`, and one on the platform gateway
- **WHEN** each one's service address is answered as `127.0.0.1:41000`
- **THEN** the remote one is recorded as `10.77.0.2:41000` and the local one as `127.0.0.1:41000`

### Requirement: `sandbox/FR-339` — a remote gateway runs its own gateway over the platform's workspace

A remote gateway host SHALL run the ex_sandbox gateway release the platform
locks, as its gateway account, with the platform's workspace root bound at
the same path into that unit alone. The workspace SHALL reach it over the
private link only, exported to that host's link address alone, every request
acting as the platform account. The gateway account's subordinate id range
SHALL equal the platform account's, and no other account on the gateway host
SHALL hold ids in it. The platform host's own gateway unit SHALL bind nothing.

#### Scenario: the remote unit binds the workspace, the platform's binds nothing {#sandbox/FR-339/S1}
- **GIVEN** the gateway unit rendered for the platform host and for a remote gateway account `acme-gw`
- **WHEN** each unit is read
- **THEN** the remote one runs as `acme-gw`, binds the mounted export at `/var/lib/acme/tenants` and requires that mount
- **AND** the platform one runs as `acme` and binds nothing

### Requirement: `sandbox/FR-340` — a remote sandbox reaches its database at the platform's socket path

A remote gateway host SHALL serve the platform's sandbox pooler at the same
socket path the platform host serves it, relayed over the private link to the
pooler's link address, so a sandbox reads the same database address wherever
it is placed and moves between hosts with its workspace unchanged.

#### Scenario: the relay listens at the platform's socket path and forwards over the link {#sandbox/FR-340/S1}
- **GIVEN** the relay unit rendered for a remote gateway of product `acme` whose platform link address is `10.77.0.1`
- **WHEN** the unit is read
- **THEN** it listens at `/run/acme-db/.s.PGSQL.6432` and forwards to `10.77.0.1:6432`
- **AND** it keeps its socket directory across restarts, so a running sandbox's bind still holds the socket
