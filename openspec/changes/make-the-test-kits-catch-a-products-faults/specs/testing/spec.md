## ADDED Requirements

### Requirement: `testing/FR-1086` - a tenant resource refuses every read without a tenant

The test kit SHALL provide a helper that, for every resource the isolation helper of `testing/FR-296` selects, runs each read the resource offers with no tenant: every read action, with generated arguments when it takes any, and a count, an existence check and a get by primary key through its primary read. Each SHALL end in an error that names the missing tenant. Any other outcome, an empty result included, SHALL fail the helper, naming the resource and the read. A resource whose multitenancy is declared global SHALL be listed by name as readable without a tenant and SHALL NOT fail. A read the helper cannot generate arguments for SHALL be reported as skipped, by name, and a run that checks no read SHALL fail.

#### Scenario: a read that bypasses the tenant {#testing/FR-1086/S1}
- **GIVEN** a resource with attribute multitenancy whose named read `:everything` declares `multitenancy :bypass`
- **WHEN** the helper runs over its domain
- **THEN** it fails naming the resource and `:everything`

#### Scenario: every kind of read is tried {#testing/FR-1086/S2}
- **GIVEN** a resource with attribute multitenancy, a primary read and a named read `:by_number` with a required argument, all keeping the tenant
- **WHEN** the helper runs over its domain
- **THEN** it passes and lists the primary read, `:by_number`, the count, the existence check and the get as checked

#### Scenario: a global resource is listed, not failed {#testing/FR-1086/S3}
- **GIVEN** a resource whose multitenancy declares `global? true`
- **WHEN** the helper runs over its domain
- **THEN** it does not fail on that resource and lists it by name as readable without a tenant

### Requirement: `testing/FR-1087` - the kit seeds a tenant's row under row-level security

The seed helper SHALL take a `tenant:` option and write the row as that tenant: the resource's multitenancy attribute SHALL hold the tenant, and the tenant setting the product declares (`testing/FR-304`) SHALL hold the tenant for that write only, so the policy's check admits the row. After the call the setting SHALL hold what it held before. A seed without `tenant:` SHALL behave as it does without row-level security. A tenant resource seeded without `tenant:` on a table whose policy binds the run's role SHALL fail before writing, naming the resource and the `tenant:` option, instead of the database's policy error.

#### Scenario: a tenant row under forced row-level security {#testing/FR-1087/S1}
- **GIVEN** a tenant table with row-level security enabled and forced, and a run's role that does not own it and is not exempt
- **WHEN** a test seeds a row of its resource with `tenant: a`
- **THEN** the row is written with its tenant attribute holding `a`, a read run for `a` finds it, and the tenant setting holds afterwards what it held before

#### Scenario: no tenant is named {#testing/FR-1087/S2}
- **GIVEN** the same table and role
- **WHEN** a test seeds a row of its resource without `tenant:`
- **THEN** the call fails naming the resource and `tenant:`, and no row is written

### Requirement: `testing/FR-1088` - a product compiles the web kit with only what it uses

A product that depends on `lagrange_test_kit_web` for its tests SHALL compile it alongside the platform packages the product itself depends on, and SHALL NOT fetch or compile a platform package that only the kit's own suite uses. No module from a dependency's `test/support` SHALL be compiled into the product's build. The product SHALL need no configuration for the kit beyond the options the kit's README lists. A kit module that needs a platform package the product does not depend on SHALL be left out of the product's build, and a use of it SHALL fail at compile time naming the package to add.

#### Scenario: a product with the resource layer only {#testing/FR-1088/S1}
- **GIVEN** a fixture product in a Mix project of its own that depends on `lagrange_resource`, `lagrange_test_kit` and `lagrange_test_kit_web`, with test config naming only its endpoint and its sign-in option
- **WHEN** its tests are compiled
- **THEN** the compile passes, `lagrange_kernel`, `lagrange_billing`, `lagrange_storage` and `lagrange_web_kit` are neither fetched nor compiled, and no module from a dependency's `test/support` is in the build

#### Scenario: a kit module that needs a missing package {#testing/FR-1088/S2}
- **GIVEN** the same fixture product
- **WHEN** one of its tests uses a kit module that needs `lagrange_web_kit`
- **THEN** the compile fails naming `lagrange_web_kit` as the package to add

## MODIFIED Requirements

### Requirement: `testing/FR-296` — every isolated resource is proven across tenants

The test kit SHALL provide a helper that, for every resource of the given
domains declaring tenant isolation, seeds a row in one tenant and asserts
that no read action run for another tenant returns it and that no update
or destroy for another tenant changes it. A leak SHALL fail naming the
resource and the action. A resource the helper cannot seed SHALL be
reported as skipped, by name.

A resource SHALL count as declaring tenant isolation when it declares Ash
multitenancy, by attribute or by context, as well as when it declares the
tenant isolation section. A caller MAY name the resources to prove
instead of the domains. A run that checks no action SHALL fail, naming
the domains and each skipped resource with its reason (`verification/FR-006`).

#### Scenario: a leaking read fails {#testing/FR-296/S1}
- **WHEN** a resource's read action loses the tenant filter
- **THEN** the helper fails naming that resource and action

#### Scenario: an isolated domain passes {#testing/FR-296/S2}
- **WHEN** every isolated resource's actions keep the tenant
- **THEN** the helper passes and lists any skipped resource

#### Scenario: attribute multitenancy without the section is proven {#testing/FR-296/S3}
- **GIVEN** a domain whose resources declare `multitenancy strategy: :attribute` and no tenant isolation section
- **WHEN** the helper runs over it, and again after one resource's read action loses the tenant filter
- **THEN** the first run lists each resource's read, update and destroy as checked, and the second fails naming that resource and action

#### Scenario: a proof over nothing fails {#testing/FR-296/S4}
- **GIVEN** a domain with no tenant-scoped resource, and another whose every resource is skipped
- **WHEN** the helper runs over each
- **THEN** both runs fail, the first naming the domain and the second naming each resource with its skip reason

#### Scenario: named resources {#testing/FR-296/S5}
- **GIVEN** a domain with tenant-scoped resources R1 and R2
- **WHEN** the helper runs with `resources: [R1]`
- **THEN** it proves R1's actions and none of R2's

### Requirement: `testing/FR-304` — every tenant table has a policy, proven with RLS on

The gate SHALL fail when a tenant table has no derived policy or a derived
policy names no tenant table, naming each. The test kit's isolation helper
SHALL run with row-level security enabled.

The helper SHALL find the tenant tables by the policy name, and set the
tenant through the setting, that the product declares once in its test
configuration; with none declared they SHALL be `lagrange_tenant` and
`lagrange.tenant`. When the run's role owns the tenant tables, or may take
a role the product names that owns them, the helper SHALL enable and force
row-level security on them for the test's transaction only. Otherwise it
SHALL alter no table and SHALL require row-level security already enabled
and forced on each tenant table, and the proof SHALL run as the product's
role runs, with the policy and the action together. A tenant table the
helper can neither alter nor finds forced SHALL fail the helper before any
proof, naming the table and both ways to meet the rule, instead of the
database's permission error.

#### Scenario: a table without a policy fails {#testing/FR-304/S1}
- **WHEN** a tenant resource opts out of the transformer
- **THEN** the gate fails naming its table

#### Scenario: an orphan policy fails {#testing/FR-304/S2}
- **WHEN** a migration keeps a policy for a table no resource declares
- **THEN** the gate fails naming the policy

#### Scenario: the helper runs with RLS on {#testing/FR-304/S3}
- **WHEN** `LagrangeTestKit.TenantIsolation.assert_isolated/2` runs
- **THEN** row-level security is enabled on every tenant table for its duration

#### Scenario: the product's own policy name {#testing/FR-304/S4}
- **GIVEN** tenant tables whose policy is named `tenant_isolation`, and a test configuration that declares that name and the setting the policy reads
- **WHEN** the helper runs
- **THEN** those tables are its tenant tables, and a read action that loses the tenant filter fails naming the resource and the action

#### Scenario: a non-owner role over forced row-level security {#testing/FR-304/S5}
- **GIVEN** tenant tables owned by another role with row-level security enabled and forced, and a run's role that neither owns them nor bypasses row-level security
- **WHEN** the helper runs over a domain whose actions keep the tenant
- **THEN** it passes and runs no `ALTER TABLE`

#### Scenario: a table neither owned nor forced {#testing/FR-304/S6}
- **GIVEN** the same role, and one tenant table whose row-level security is enabled but not forced
- **WHEN** the helper runs
- **THEN** it fails before any proof, naming that table, forced row-level security and the owner role option
