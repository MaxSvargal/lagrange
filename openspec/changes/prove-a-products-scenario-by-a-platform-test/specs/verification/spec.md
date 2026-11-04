## ADDED Requirements

Reason (`testing/FR-931`): a product whose requirement the platform meets
has no way to count the platform's test as its proof, and keeps a
duplicate or an unwatched baseline row.

### Requirement: `verification/FR-1006` — a coverage row links a product scenario to a platform scenario

When the `openspec: [coverage:]` setting names a map, `ScenarioLinks`
SHALL count a product scenario as linked by a row naming it and a platform
scenario or requirement id, when an `upstream:` root's living specs hold
the platform id. With no `coverage:` setting, links SHALL be counted as
before.

#### Scenario: a mapped scenario is linked {#verification/FR-1006/S1}
- **GIVEN** a product scenario `orders/FR-001/S1` that no product test keys, and an upstream whose living specs hold `accounts/FR-047/S1`
- **WHEN** the map holds `orders/FR-001/S1` and `accounts/FR-047/S1`, and the OpenSpec check runs
- **THEN** `orders/FR-001/S1` is not reported unlinked

#### Scenario: a requirement id links the row {#verification/FR-1006/S2}
- **GIVEN** the same upstream, and a row naming `accounts/FR-047` instead of the scenario
- **WHEN** the OpenSpec check runs
- **THEN** `orders/FR-001/S1` is not reported unlinked

### Requirement: `verification/FR-1007` — a coverage row that no longer holds fails

A coverage row SHALL be a failing finding, naming the row and why, when
no upstream living spec holds its platform id, or when no living product
spec holds its product scenario.

#### Scenario: a bump that retires the platform scenario fails {#verification/FR-1007/S1}
- **GIVEN** the row of `verification/FR-1006/S1`, and an upstream root whose new version no longer holds `accounts/FR-047/S1`
- **WHEN** the OpenSpec check runs
- **THEN** the step fails, naming the row and the platform id, and `orders/FR-001/S1` is reported unlinked

#### Scenario: a row for a retired product scenario fails {#verification/FR-1007/S3}
- **GIVEN** a row naming a product scenario that no living product spec holds
- **WHEN** the OpenSpec check runs
- **THEN** the step fails, naming the row as stale
