## ADDED Requirements

### Requirement: `testing/FR-304` — every tenant table has a policy, proven with RLS on

The gate SHALL fail when a tenant table has no derived policy or a derived
policy names no tenant table, naming each. The test kit's isolation helper
SHALL run with row-level security enabled.

#### Scenario: a table without a policy fails {#testing/FR-304/S1}
- **WHEN** a tenant resource opts out of the transformer
- **THEN** the gate fails naming its table

#### Scenario: an orphan policy fails {#testing/FR-304/S2}
- **WHEN** a migration keeps a policy for a table no resource declares
- **THEN** the gate fails naming the policy

#### Scenario: the helper runs with RLS on {#testing/FR-304/S3}
- **WHEN** `LagrangeTestKit.TenantIsolation.assert_isolated/2` runs
- **THEN** row-level security is enabled on every tenant table for its duration
