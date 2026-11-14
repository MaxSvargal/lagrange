## ADDED Requirements

### Requirement: `platform/FR-250` - a generated organization-scoped resource carries the derived policy

`LagrangeGen.Resources.Scoped` SHALL write a resource of scope `organization`
with the `Lagrange.Resource` extension and a `tenant_isolation` block, so
that the row-level security policy of `platform/FR-078`, derived on its
multitenancy attribute `organization_id` by `platform/FR-248`, appears in the
migration and the snapshot `mix ash.codegen` writes for it. The block SHALL
declare `isolated?(:by_check)` with a reason naming the member and role
checks. A resource of scope `account` SHALL be written as before. The
`lagrange_gen` suite SHALL generate an organization-scoped sample, compile it
and read the snapshot of its table, and SHALL fail when the generated
resource lacks the extension.

#### Scenario: the template names the extension and the isolation {#platform/FR-250/S1}
- **WHEN** a plan with an organization-scoped entity is rendered
- **THEN** the entity's resource declares `extensions: [Lagrange.Resource]`, `strategy :attribute` on `organization_id`, and a `tenant_isolation` block with `isolated?(:by_check)` and a non-blank reason
- **AND** the file compiles with its domain and repo and passes the extension's verifiers

#### Scenario: the generated snapshot carries the policy {#platform/FR-250/S2}
- **GIVEN** the sample of S1 compiled
- **WHEN** the migration generator writes its snapshot
- **THEN** the snapshot's custom statements hold the `lagrange_tenant_policy` statement on `organization_id`
- **AND** the generated migration creates the policy and its `down` drops it

#### Scenario: a template without the extension fails the sample {#platform/FR-250/S3}
- **GIVEN** a template that writes the organization resource without `Lagrange.Resource`
- **WHEN** the sample test of S2 runs
- **THEN** it fails, naming the missing policy in the snapshot

#### Scenario: an account-scoped resource is unchanged {#platform/FR-250/S4}
- **WHEN** a plan with an account-scoped entity is rendered
- **THEN** its resource has no `Lagrange.Resource` extension, no `tenant_isolation` block and no policy statement

### Requirement: `platform/FR-251` - a generated application depends on the library that provides the extension

`LagrangeGen.dependencies/0` SHALL list `lagrange_resource`, vendored beside
`lagrange_app`, so that a generated resource naming `Lagrange.Resource`
resolves in the application's own build. `lagrange_app` SHALL NOT gain a
dependency on `lagrange_resource` or on `lagrange_gen`.

#### Scenario: the scaffold lists the library {#platform/FR-251/S1}
- **WHEN** `LagrangeGen.dependencies/0` is read
- **THEN** it holds a `lagrange_resource` entry with a vendored path, and `lagrange_app`'s `mix.exs` lists no `lagrange_resource` dependency
