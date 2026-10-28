## Why

Tenant isolation is enforced in the application only:

- `Lagrange.Resource.TenantOwned` gives a resource `tenant_id` and Ash
  attribute multitenancy;
- `Verifiers.TenantIsolation` fails compilation when a resource with a
  `tenant_id` or `owner_ref` declares nothing, or declares isolation with no
  tenant restriction in its policies;
- a source rule (`ash_way`) holds raw `Repo` and `Ecto` access to listed
  files.

No table has Postgres row-level security: the four package files that say
"policy" mean Ash policies. What the verifier cannot see is behaviour: an
action whose filter or preparation loses the tenant still compiles. Tests
for that are hand-written per resource, as in
`assets/cross_tenant_attachment_test.exs`, and a product gets none.

Depends on: none.

## What Changes

- `LagrangeTestKit.TenantIsolation`, a test helper. For every resource of
  the product's domains that declares `isolated?(true)`, it seeds a row in
  two tenants and asserts that each read action, run as an actor of tenant
  B, returns none of tenant A's rows, and that each update and destroy of A's
  row by B is refused.
- One line in a product test file runs it over all its resources.
- A resource whose read needs arguments it cannot generate is listed by
  name as skipped, never silently passed.

## Non-Goals

- Postgres RLS now. Every connection would need the tenant set per
  checkout, through pgbouncer in transaction mode, and operators, Oban and
  purge read across tenants by design. The behaviour test covers the gap
  RLS would cover, the action that loses its tenant, at far less cost.
  Revisit if a raw-SQL site outside the `ash_way` list is ever found.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-296`, the test kit proves every isolated
  resource's actions across tenants.

## Impact

`packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex` and
its tests; one test in each product.

## Consumers

- axonn and Reelsberry: one test file each.

Cost: one helper. Escape hatch: `skip: [Resource]` with a reason, printed
in the test output.

## Follow-ups

- `prepare-row-level-security` makes this helper run with row-level
  security enabled (`testing/FR-304/S3`).
