## ADDED Requirements

### Requirement: `platform/FR-245` - a product may keep the platform's tables in their own schema

When a product names a Postgres schema for the platform's tables, every
persisted platform resource SHALL read and write its table in that
schema, and the platform's migrations SHALL create, alter and record
those tables there, leaving every table outside it untouched. Role
setup, ownership and grants, and the test kit's database cleanup and
isolation helpers SHALL cover the platform's tables in that schema.
With no schema named, the platform's tables SHALL stay in `public` as
before. A migrate run whose config names a schema while the platform's
tables already exist in `public` SHALL stop before any change, naming
the tables found and the two ways on: unset the schema, or move the
tables.

#### Scenario: a product with its own tables of the same names {#platform/FR-245/S1}
- **GIVEN** a database whose `public` schema holds a product's own `users`, `tenants`, `tokens`, `memberships` and `invitations` tables with rows, and a config naming the schema `lagrange`
- **WHEN** the platform's migrations run and a member signs up through the platform
- **THEN** the platform's tables exist in `lagrange`, the member's row is in `lagrange.users`, and the product's five tables keep their columns and rows

#### Scenario: no schema named {#platform/FR-245/S2}
- **GIVEN** a config with no table schema
- **WHEN** the platform's migrations run
- **THEN** the platform's tables are created in `public` with the same names, and the resource snapshots are unchanged

#### Scenario: a schema named over tables already in public {#platform/FR-245/S3}
- **GIVEN** a database whose platform tables exist in `public`, and a config that now names the schema `lagrange`
- **WHEN** the platform's migrations run
- **THEN** the run stops before any change, naming `users` and the other platform tables found in `public`, and no table is created in `lagrange`

#### Scenario: the application role works in the schema {#platform/FR-245/S4}
- **GIVEN** the schema `lagrange` named, roles created and ownership handed over
- **WHEN** a test connected as the application role writes a tenant's row, the suite's cleanup runs, and the tenant isolation helper runs over the platform's domains
- **THEN** the write succeeds, the cleanup empties the platform's tables in `lagrange`, and the helper finds and proves each tenant table there
