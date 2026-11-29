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

## MODIFIED Requirements

### Requirement: `platform/FR-014` — the SDK's generator and the library an application runs are two packages

The tenant SDK SHALL ship what writes an application and what a written
application names as two packages. `lagrange_gen` SHALL hold the generators,
the catalog items and the plan they apply, and an application SHALL list it
for development and test only. `lagrange_app` SHALL hold every SDK module that
generated code, or a check the platform runs inside an application, names,
except the `Lagrange.Resource` extension, which `lagrange_resource` holds and
the generated application lists as a dependency (`platform/FR-251`).
`lagrange_app` SHALL NOT depend on Igniter or on `lagrange_gen`. Neither package
SHALL depend on an Axonn package or name an `Axonn.` module, and each SHALL
define modules only under its own root (`LagrangeGen`, `LagrangeApp`). The
catalog SHALL run a generator item as `mix lagrange_gen.gen.<id>`. A generated
application's `.gatehouse.exs` MAY name an `LagrangeGen` check, since its
gates run in development and test only (`verification/FR-066`).

#### Scenario: generated code names only the runtime library {#platform/FR-014/S1}
- **WHEN** an application with an entity and an operation is generated, and the SDK names in its files are collected
- **THEN** none outside `.gatehouse.exs` is an `AxonnKit.` or `LagrangeGen.` name, and each `LagrangeApp.` name is a module `lagrange_app` defines, and a `Lagrange.Resource` name is the one name outside `LagrangeApp.` that generated files may carry

#### Scenario: the runtime library has no Igniter dependency {#platform/FR-014/S2}
- **WHEN** `lagrange_app`'s dependencies and source are read
- **THEN** it lists no `igniter` dependency and no source file names `Igniter`

#### Scenario: neither package reaches into Axonn {#platform/FR-014/S3}
- **WHEN** the two packages' dependencies and modules are read
- **THEN** neither depends on an Axonn package or names an `Axonn.` module, `lagrange_app` does not depend on `lagrange_gen`, each defines modules only under its own root, and no package defines `AxonnKit`

#### Scenario: the catalog runs the generator package {#platform/FR-014/S4}
- **WHEN** a generator item is installed
- **THEN** the command the catalog runs is `mix lagrange_gen.gen.<id>`, and every item `lagrange_gen` ships is in the catalog
