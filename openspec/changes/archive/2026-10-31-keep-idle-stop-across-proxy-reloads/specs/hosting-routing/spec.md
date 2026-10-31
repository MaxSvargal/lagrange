## ADDED Requirements

### Requirement: `routing/FR-060` — a route change the platform made does not cost the idle sweep a pass

The platform SHALL NOT write a route set to the proxy that equals the one the proxy already holds. Before it writes a changed set, it SHALL complete a request-activity pass, and once the write succeeds that pass SHALL be the last one before a reload. The first pass after it SHALL count every request the proxy reports as served since that reload, and SHALL be authoritative. A counter that went down with no such pass before it SHALL keep the pass non-authoritative, and so SHALL a write that failed.

#### Scenario: a host served after a route change is recorded {#routing/FR-060/S1}

- **WHEN** an authoritative pass has counted a host, the platform writes a changed route set, the proxy resets its counters, and the host serves requests
- **THEN** the next pass is authoritative
- **AND** it records the host's sandbox as requested

#### Scenario: a host not served since the route change is not recorded {#routing/FR-060/S2}

- **WHEN** the platform writes a changed route set and, since the reload, only another host has served requests
- **THEN** the next pass is authoritative
- **AND** it records no request for the first host's sandbox

#### Scenario: a reset the platform did not cause still holds the sweep {#routing/FR-060/S3}

- **WHEN** a host's counter goes down with no route write before it
- **THEN** the next pass is not authoritative and records nothing

#### Scenario: an unchanged route set is not written {#routing/FR-060/S4}

- **WHEN** the platform reconciles a route set equal to the one the proxy holds
- **THEN** it sends the proxy no configuration write

### Requirement: `routing/FR-051` — a proxy that has served nothing since its last reload is a quiet pass, not a failed one

A request-activity pass that reads a well-formed metrics body carrying no
per-host request metric at all SHALL complete, and SHALL NOT be retried or
reported as a failure. The proxy registers that metric on the first request it
serves after a configuration reload, so its absence is the ordinary state of a
deployment nobody has requested since the last route change. The platform
SHALL log it at debug level only.

Such a pass SHALL record no request activity and SHALL NOT be authoritative:
the idle sweep MUST NOT stop a sandbox on its strength, because absence says
nothing about requests served before the reload. The exception is a quiet pass
that follows the last pass before a reload the platform made
(`routing/FR-060`): it SHALL be authoritative, since nothing has been served
since a reset whose baseline is known.

A body that does not parse, a metric without its host label, and an
unreachable proxy stay failed observations.

#### Scenario: a quiet proxy completes the pass rather than failing it {#routing/FR-051/S1}

- **WHEN** the proxy's metrics body carries other metric families and no
  per-host request metric
- **THEN** the request-activity pass completes successfully

#### Scenario: the quiet pass writes no activity and does not license the idle sweep {#routing/FR-051/S2}

- **WHEN** the proxy's metrics body carries no per-host request metric
- **AND** the request-activity pass completes
- **THEN** the most recent completed pass records no hostnames
- **AND** it is not authoritative

#### Scenario: a quiet pass after the platform's own route change is authoritative {#routing/FR-051/S3}

- **WHEN** the platform writes a changed route set and the proxy has served nothing since
- **THEN** the next pass records no hostnames
- **AND** it is authoritative
