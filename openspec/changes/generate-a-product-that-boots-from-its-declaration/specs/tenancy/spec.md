## ADDED Requirements

### Requirement: `tenancy/FR-034` - a tenant resource in one line

`use Lagrange.Resource.Tenant, domain: Domain` SHALL make a resource a
Postgres-backed, policy-authorized, tenant-owned resource with the
platform repo fragment and row security, exactly as the full header does
today. Each further mechanism SHALL be an option of the same line.

#### Scenario: isolation from one line {#tenancy/FR-034/S1}
- **GIVEN** a fixture resource declared with `use Lagrange.Resource.Tenant, domain: Shop.Catalog` and one attribute
- **WHEN** a row is created in tenant A and read with tenant B's actor
- **THEN** the read returns no row, and the resource's tenant isolation declarations equal those of the same resource with the full header

#### Scenario: an unknown option {#tenancy/FR-034/S2}
- **GIVEN** a resource declared with `use Lagrange.Resource.Tenant, domain: Shop.Catalog, ledger: true` and no ledger mechanism installed
- **WHEN** it compiles
- **THEN** compilation fails, naming `:ledger` and the options the macro accepts
