## Why

`derive-row-security-from-tenant-isolation` (platform/FR-248, not yet on
main) makes a resource that uses the `Lagrange.Resource` extension and
declares attribute multitenancy carry the database row-level security
policy of `platform/FR-078`, and `mix ash.codegen` writes it into a
migration and a snapshot. Its task 2.2 found that the platform's one
generated organization-scoped resource gets none:
`LagrangeGen.Resources.Scoped` writes a plain `use Ash.Resource` with
`strategy :attribute, attribute :organization_id` and no
`Lagrange.Resource` extension, so the extension's transformer never runs on
it. `lagrange_gen` also holds no generated sample that is compiled and
migrated, so nothing would notice if the template lost the extension again.

An application generated for a tenant therefore keeps one barrier (Ash's
attribute filter and the member checks) where every platform resource and,
after change 151, RESHER have two. This change closes that gap in the
generator.

## What Changes

- `LagrangeGen.Resources.Scoped` writes an `organization` resource with
  `extensions: [Lagrange.Resource]` and a `tenant_isolation` block
  (`isolated?(:by_check)` with a reason naming the member and role checks
  and the `organization_id` filter). An `account` resource is unchanged: it
  has no multitenancy attribute and is isolated by its actor relationship.
- A generated application lists `lagrange_resource` among its dependencies
  (`platform/FR-251`), so the extension resolves.
- The migration and snapshot `mix ash.codegen` writes for a generated
  organization resource carry the policy on `organization_id`.
- `lagrange_gen`'s tests generate an organization-scoped sample, compile it
  with its domain and repo, and read the snapshot the migration generator
  writes: the policy is there. A template that omits the extension fails
  the test.
- New requirements `platform/FR-250` (the resource) and `platform/FR-251` (the dependency).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: `platform/FR-250` (a generated organization-scoped resource
  carries the derived policy), `platform/FR-251` (the dependency).

## Impact

- `lagrange_gen`: `LagrangeGen.Resources.Scoped`, `LagrangeGen.dependencies/0`,
  the golden files of organization-scoped plans, `mix.exs` test dependencies
  (`lagrange_resource`, `only: :test`); a new sample test.
- Generated applications: one more dependency, and from the next
  `mix ash.codegen` a migration creating the policy on each organization
  resource's table. Enforcement stays off until the application turns the
  switch on (`platform/FR-078/S2`).
- `lagrange_resource`, `lagrange_kernel`: none.

## Dependency

This change **depends on `derive-row-security-from-tenant-isolation`**
(branch `lane/derive-row-security`, head `15c328dd9` at drafting, not on
main). Its task 2.2 recorded the finding this change answers. Without
FR-248 the extension in a generated resource adds no policy, and the
sample's snapshot assertion cannot pass. The change is listed in
`depends_on`, and its tasks start only after FR-248 is on main.

## Consumers

- `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.entity.ex`: every application generated with an organization entity
  (`gen.entity`, `gen.plan`, `gen.organizations`).
- RESHER does not consume this: its resources use their own base
  (`Resher.Resource`).

Cost: one dependency per generated application, one `use` option and one
block in the template.
Escape hatch: delete the extension and the block from the generated file;
the application keeps Ash's filter and its checks.

## Follow-ups

- `enforce-row-security-in-generated-apps` (named, not drafted): bring the
  switch of `platform/FR-078` (`Lagrange.Platform.RowLevelSecurity`, today in
  `lagrange_kernel`) to a generated application, so the policy this change
  creates is enforced there. Until it lands the policy is inert, and the
  generated application's usage rules say so.
- `SCR-001` (`scr/001-name-the-extension-library-in-fr-014.md`): rewords
  `platform/FR-014` for the new dependency. Accepted 2026-11-24; the
  MODIFIED block is in `specs/platform/spec.md`.

## Non-Goals

- The derivation itself, the compile-time key check and `tables/0`
  (FR-248).
- Turning enforcement on in a generated application: the follow-up above.
  The switch lives in `lagrange_kernel`, which a generated application does
  not depend on; the policy is created and stays inert.
- `tenant_content` on generated resources: what is erased or exported when
  an organization leaves is the application's decision.
- Account-scoped and visitor-scoped entities.

## Assumptions

- `isolated?(:by_check)` is the honest declaration: the generated
  policies call member and role check modules, which
  `Lagrange.Resource.Verifiers.TenantIsolation` does not grade.
  `isolated?(true)` would need a recognised tenant comparison in the
  policies.
- A generated application that already compiles with the old template is
  regenerated, not patched, as for any template change
  (`mix lagrange_gen.upgrade`).
