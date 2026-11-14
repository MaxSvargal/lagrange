## ADDED Requirements

### Requirement: `platform/FR-248` - attribute multitenancy carries the derived policy

A resource whose Ash multitenancy is the attribute strategy SHALL carry the
policy of `platform/FR-078` on its multitenancy attribute, whether or not it
declares `tenant_content`, unless it declares `isolated?(false)` or opts out
of the platform policy. A product SHALL opt out, with one documented config
key, every resource whose policy would come from its attribute multitenancy
alone, and a resource SHALL opt out with one documented declaration that
carries a reason; a declaration without a reason SHALL fail compilation. An
opted-out resource SHALL carry neither the policy nor the change and
preparation that set `lagrange.tenant`, and its table SHALL be left out of
the tables the switch and the coverage check read. A resource whose
`tenant_content` key and multitenancy attribute differ SHALL fail
compilation, naming both. The tables the switch enforces and the coverage
check of `testing/FR-304` reads SHALL include every table that carries the
policy among the configured domains. The derived policy SHALL be composed so
that, beside any other policy on its table, it can only narrow the rows that
policy admits; on a table with no other policy it SHALL admit exactly the
current tenant's rows. Turning the switch off SHALL disable row-level
security only on a table whose policies are all the platform's; a table that
carries any other policy SHALL keep its row-level security flags, and the
command SHALL name it.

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

#### Scenario: a product opts out {#platform/FR-248/S5}
- **GIVEN** a product with the opt-out key set and a resource with attribute multitenancy on `tenant_id`
- **WHEN** the resource is compiled, `mix ash.codegen --check` runs and one create action runs in a transaction
- **THEN** the resource carries no `lagrange_tenant_policy` statement and no tenant-setting change or preparation, codegen reports no drift, the action issues no `set_config` query for `lagrange.tenant`, and `tables/0` omits the table

#### Scenario: a resource opts out with a reason {#platform/FR-248/S6}
- **WHEN** one resource declares the resource opt-out with a reason and another declares it without one
- **THEN** the first compiles with no derived policy, change or preparation, and the second fails compilation naming the resource and the missing reason

#### Scenario: beside a product policy it only narrows {#platform/FR-248/S7}
- **GIVEN** a table with a product's own permissive policy on `tenant_id` reading `app.tenant_id`, the derived policy, row-level security enabled and forced, and one row of tenant A and one of tenant B
- **WHEN** a raw query selects every row in a transaction with `lagrange.tenant` set to A and `app.tenant_id` set to B, and again with both set to A
- **THEN** the first returns no row and the second returns only tenant A's row

#### Scenario: alone it admits the current tenant {#platform/FR-248/S8}
- **GIVEN** the table of S7 without the product's policy
- **WHEN** a raw query selects every row in a transaction with `lagrange.tenant` set to A
- **THEN** it returns only tenant A's row

#### Scenario: the disable paths keep a product's barrier {#platform/FR-248/S9}
- **GIVEN** the table of S7 and a table carrying only the derived policy, both with row-level security enabled and forced, and the switch off
- **WHEN** `mix lagrange.rls --disable`, `mix lagrange.migrate` and the release migrate each run
- **THEN** after each, the first table still has `relrowsecurity` and `relforcerowsecurity` true and the command's output names it, and the second has both false
