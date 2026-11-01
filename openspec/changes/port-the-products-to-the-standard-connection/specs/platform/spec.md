## ADDED Requirements

### Requirement: `platform/FR-093` — products share one shape

The wiring findings SHALL name each place a product departs from the standard shape: the product module's name and path, its contexts location, its agent document, its `Repo` options and its `Application` children beyond the standard ones. A departure with a reason recorded on the product definition SHALL NOT be a finding.

#### Scenario: an unusual product module {#platform/FR-093/S1}
- **WHEN** a product's definition module is not `<App>.Product`
- **THEN** the findings name the module and the standard name

#### Scenario: a recorded reason {#platform/FR-093/S2}
- **WHEN** a product records a reason for keeping an `Application` child
- **THEN** the findings do not name that child

### Requirement: `platform/FR-094` — the platform serves what every product needs

The platform SHALL provide a health endpoint, a tenant data export endpoint and the telemetry metrics of its own events, so that a product mounts them rather than writing them.

#### Scenario: health {#platform/FR-094/S1}
- **WHEN** a product mounts the platform's health endpoint and its repo is down
- **THEN** the endpoint answers unhealthy and names the failing part

#### Scenario: export {#platform/FR-094/S2}
- **WHEN** a tenant's owner asks for the export, and a non-owner asks for the same export
- **THEN** the owner receives the archive and the other is refused

#### Scenario: metrics {#platform/FR-094/S3}
- **WHEN** the platform's metrics list is read
- **THEN** each metric names an event in the emitting package's `events/0`
