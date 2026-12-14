## ADDED Requirements

### Requirement: `tenancy/FR-042` - a product names its unowned tables

`Lagrange.Tenancy.Purge.run/1` SHALL delete an organization's rows from exactly the tables `config :lagrange, Lagrange.Tenancy, unowned_tables:` names, as `{table, tenant_column}`, and SHALL name none by default. The kernel SHALL name no product table.

#### Scenario: a product without unowned tables offboards {#tenancy/FR-042/S1}

- **GIVEN** a database with no `sandbox_availability_backfill` table and no `unowned_tables` configured
- **WHEN** `Purge.run/1` runs for an organization with content
- **THEN** it returns `{:ok, counts}` and the counts name no unowned table

#### Scenario: a configured unowned table is purged for that organization only {#tenancy/FR-042/S2}

- **GIVEN** `unowned_tables: [{"extra_rows", "owner_ref"}]` and rows of two organizations in `extra_rows`
- **WHEN** `Purge.run/1` runs for the first organization
- **THEN** its rows are gone, the second organization's rows remain, and the counts carry `"extra_rows"`
