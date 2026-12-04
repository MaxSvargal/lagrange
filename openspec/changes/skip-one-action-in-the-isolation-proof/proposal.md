## Why

`LagrangeTestKit.TenantIsolation.assert_isolated/2` takes `skip:` as `{resource, reason}` and drops the whole resource (`packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:298`). With `fail-a-read-that-hides-its-own-tenants-row`, a read that does not return its own tenant's row fails the run, and the remedy is that `skip:`. A product whose one named read takes an argument the helper cannot fill to match the seeded row then skips the resource, and the proof of its primary read, update and destroy is lost with it. That draft's design names this risk.

RESHER's tenant isolation tests run several named reads per resource (`resher@577cce874476:test/resher/extensions/tenant_isolation_test.exs:413-418`, reads by kind, field and owner), so the trade is real for the first product that moves onto the helper.

## What Changes

- `skip:` also takes `{{resource, action}, reason}`: that action is listed as skipped with the reason, and every other action of the resource is still proven (`testing/FR-1638`).
- A `{resource, reason}` entry keeps its meaning.

## Non-Goals

- Generating argument values from a read's filter.
- The tenant-required helper's `skip:`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1638` added.

## Impact

- `lagrange_test_kit`: `LagrangeTestKit.TenantIsolation` (`plan/2`, `plan/3`), its doc and CHANGELOG.

## Consumers

- Generated apps: `packages/lagrange_gen/usage-rules.md` points every generated app at one `assert_isolated/2`; a generated named read with an argument keeps its resource proven.
  - Cost: none; the old entry form keeps working.
  - Escape hatch: the resource-wide `skip:` entry.
- RESHER: `resher@0586cedac9bc:openspec/changes/207-move-tests-onto-lagrange-test-kit/tasks.md:30` moves 9 isolation files onto the helper; its named reads are skipped one by one instead of by resource.
  - Cost: one `skip:` entry per read the helper cannot fill.
  - Escape hatch: the resource-wide entry.
