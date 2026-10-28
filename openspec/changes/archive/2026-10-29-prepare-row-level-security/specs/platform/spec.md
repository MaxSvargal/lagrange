## ADDED Requirements

### Requirement: `platform/FR-078` — tenant tables carry derived row-level security behind one switch

Every table of a resource that declares tenant content or tenant isolation
SHALL get a row-level security policy derived from that declaration and
emitted into the generated migrations. The policy SHALL admit only rows
whose tenant equals the transaction-local `lagrange.tenant` setting.
Enforcement SHALL stay off until the product enables it with one config
switch. The platform repo SHALL set the tenant only transaction-locally.

#### Scenario: a new tenant resource gets a policy {#platform/FR-078/S1}
- **WHEN** a resource declaring `tenant_content` is added and `mix ash.codegen` runs
- **THEN** the migration creates its policy on the tenant key

#### Scenario: off by default {#platform/FR-078/S2}
- **WHEN** the migrations run and the switch is unset
- **THEN** each policy exists and row-level security is not enabled on its table

#### Scenario: on, another tenant's row is invisible {#platform/FR-078/S3}
- **WHEN** RLS is enabled and a raw query in tenant A's transaction selects tenant B's row
- **THEN** no row is returned

#### Scenario: the setting does not outlive the transaction {#platform/FR-078/S4}
- **WHEN** a transaction sets tenant A and commits, and the next checkout of the same connection reads `current_setting('lagrange.tenant', true)`
- **THEN** it reads NULL

#### Scenario: a system path reads across tenants {#platform/FR-078/S5}
- **WHEN** RLS is enabled and the purge runs on the system repo
- **THEN** it removes the offboarded tenant's rows and no other tenant's
