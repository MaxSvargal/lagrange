## Why

Three pieces of code assert tenant isolation, with different seeding and
different expectations, each used by several packages (review of
2026-12-01):

- `packages/lagrange_resource/test_kit/lagrange/test_kit/isolation.ex:2`
  (platform FR-005 to FR-007);
- `packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:1`
  (`testing/FR-296`);
- the derived `another_tenant` examples of
  `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/derive.ex:112`.

A fix to one leaves the others as they were: the derived read expects an
empty result without first showing that the same tenant sees the seeded
row, so a policy that hides the row from everyone passes it. A resource
can be isolated by one check and untested by another. It depends on
`record-the-mounted-suites-tests`, which runs the derived examples in
every package's mounted suite.

## What Changes

- **One isolation check.** The derived `another_tenant` examples are the
  only implementation. Each carries a same-tenant control: the same call
  by the row's own tenant must see or change the row before the other
  tenant's empty or refused answer counts.
- **The other two become thin wrappers** over it for their current users,
  then go once their callers move; their requirement ids stay keyed to
  the derived examples.
- **One key.** Under `unify-the-checks-under-one-key` the isolation check
  is keyed by the scenario ids of the requirements it proves.

## Consumers

- Lagrange: `packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex`,
  `packages/lagrange_resource/test_kit/lagrange/test_kit/isolation.ex` and
  the packages that call them.
- RESHER through its pin: tenant isolation of every resource with
  company data.

Cost: the wrappers' users move to the derived examples once.
Escape hatch: a resource whose isolation the generator cannot draw keeps
a hand check with `escape:`, counted.

## Impact

Tenant isolation is a refusal-on-harm area, so the person approves it.
