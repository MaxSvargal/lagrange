## ADDED Requirements

### Requirement: `deployment/FR-299` - a host that takes uploads runs a virus scanner

A host that declares the antivirus role SHALL run clamd and its
signature updater as services that start at boot, with clamd listening
on a local Unix socket that the product's account may connect to and no
other account outside the product's group may, and with a memory limit
that the host's memory budget counts. The updater SHALL fetch signatures
from the mirror the host's `lagrange_clamav_mirror` names, and from
`database.clamav.net` when the host does not set it. The host's alerting SHALL fire
when clamd does not answer a `PING` or its signatures are older than
three days, and SHALL resolve when both are healthy again. A second
converge SHALL report no change. A host that does not declare the role
SHALL get none of it.

#### Scenario: a host that declares the role {#deployment/FR-299/S1}
- **GIVEN** a host whose vars declare the antivirus role for product `shop`
- **WHEN** it is converged twice
- **THEN** clamd answers `PONG` on its socket as `shop`'s account, another account outside `shop`'s group is refused, the updater's timer is active, and the second converge reports `changed=0`

#### Scenario: clamd stops {#deployment/FR-299/S2}
- **GIVEN** a converged host with the role
- **WHEN** clamd is stopped and the alerting check runs
- **THEN** an alert fires naming clamd and the socket, and it resolves after clamd starts and the check runs again

#### Scenario: a host without the role {#deployment/FR-299/S3}
- **GIVEN** a host whose vars do not declare the role
- **WHEN** it is converged
- **THEN** no clamd package, unit, socket or alert check exists on it

#### Scenario: a host names its own mirror {#deployment/FR-299/S4}
- **GIVEN** a host whose vars set `lagrange_clamav_mirror: mirror.example.test`
- **WHEN** the role is converged twice
- **THEN** `freshclam.conf` holds `DatabaseMirror mirror.example.test` and no other `DatabaseMirror` line, a host that sets nothing holds `DatabaseMirror database.clamav.net`, and the second converge reports `changed=0`
