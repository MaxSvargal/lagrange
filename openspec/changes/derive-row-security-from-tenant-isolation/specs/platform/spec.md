## ADDED Requirements

### Requirement: `platform/FR-248` - attribute multitenancy carries the derived policy

A resource whose Ash multitenancy is the attribute strategy SHALL carry the
policy of `platform/FR-078` on its multitenancy attribute, whether or not it
declares `tenant_content`, unless it declares `isolated?(false)`. A resource
whose `tenant_content` key and multitenancy attribute differ SHALL fail
compilation, naming both. The tables the switch enforces and the coverage
check of `testing/FR-304` reads SHALL include every table that carries the
policy among the configured domains.

#### Scenario: a policy without tenant content {#platform/FR-248/S1}
- **WHEN** a resource with attribute multitenancy on `tenant_id` and no `tenant_content` is compiled and `mix ash.codegen` runs
- **THEN** the migration creates its policy on `tenant_id`

#### Scenario: the switch enforces it {#platform/FR-248/S2}
- **GIVEN** the table of S1 migrated, with a row of tenant A and a row of tenant B
- **WHEN** the switch is applied on and a raw query in tenant A's transaction selects tenant B's row
- **THEN** the table enforces row-level security and no row is returned
- **AND** the coverage check names the table neither missing nor unmigrated

#### Scenario: opting out keeps the table without a policy {#platform/FR-248/S3}
- **WHEN** a resource with attribute multitenancy declares `isolated?(false)` and no `tenant_content`
- **THEN** no policy is derived for it, and the switch leaves its table alone

#### Scenario: two tenant attributes fail the build {#platform/FR-248/S4}
- **WHEN** a resource declares `tenant_content` on `owner_ref` and attribute multitenancy on `tenant_id`
- **THEN** compilation fails naming the resource, `owner_ref` and `tenant_id`
