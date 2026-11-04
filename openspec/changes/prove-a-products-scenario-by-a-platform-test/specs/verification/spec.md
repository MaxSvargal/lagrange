## ADDED Requirements

Reason (`testing/FR-931`): a product whose requirement the platform meets
has no way to count the platform's test as its proof, and keeps a
duplicate or an unwatched baseline row.

### Requirement: `verification/FR-1006` — a coverage row links a product scenario to a platform test

When the `openspec: [coverage:]` setting names a map, `ScenarioLinks`
SHALL count a product scenario as linked by a row naming it, a platform
scenario or requirement id, and a test path, when the test file exists
under an `upstream:` root, the test carries the platform id as a key (or,
for a requirement id, a scenario under it), and that root's living specs
hold the platform id. With no `coverage:` setting, links SHALL be counted
as before.

#### Scenario: a mapped scenario is linked {#verification/FR-1006/S1}
- **GIVEN** a product scenario `orders/FR-001/S1` that no product test keys, and an upstream test `test/accounts/invite_test.exs` keyed `accounts/FR-047/S1`, which the upstream's specs hold
- **WHEN** the map holds `orders/FR-001/S1`, `accounts/FR-047/S1`, `test/accounts/invite_test.exs`, and the OpenSpec check runs
- **THEN** `orders/FR-001/S1` is not reported unlinked

#### Scenario: a requirement id is carried by any of its scenarios {#verification/FR-1006/S2}
- **GIVEN** the same upstream test, and a row naming `accounts/FR-047` instead of the scenario
- **WHEN** the OpenSpec check runs
- **THEN** `orders/FR-001/S1` is not reported unlinked

### Requirement: `verification/FR-1007` — a coverage row that no longer holds fails

A coverage row SHALL be a failing finding, naming the row and why, when
its test file is missing under every `upstream:` root, when the test no
longer carries the row's platform id, when no upstream living spec holds
that id, or when no living product spec holds the row's product scenario.

#### Scenario: a bump that deletes the test fails {#verification/FR-1007/S1}
- **GIVEN** the row of `verification/FR-1006/S1`, and an upstream root whose new version no longer holds `test/accounts/invite_test.exs`
- **WHEN** the OpenSpec check runs
- **THEN** the step fails, naming the row and the missing file, and `orders/FR-001/S1` is reported unlinked

#### Scenario: a rekeyed test fails {#verification/FR-1007/S2}
- **GIVEN** the same row, and the upstream test now keyed `accounts/FR-048/S1` only
- **WHEN** the OpenSpec check runs
- **THEN** the step fails, naming the row and the key it no longer carries

#### Scenario: a row for a retired product scenario fails {#verification/FR-1007/S3}
- **GIVEN** a row naming a product scenario that no living product spec holds
- **WHEN** the OpenSpec check runs
- **THEN** the step fails, naming the row as stale
