## Why

A domain suite runs each derived example after its generated base, in the same test (`packages/lagrange_resource/test_kit/lagrange/test_kit/examples/domain.ex:143`), and both seed their rows from the same fixed draw (`Generated.values/2`, seeded by `{resource, action}`). On a resource whose identity is checked eagerly, the example's row collides with the base's: lane derive1-1125, building the refusals of `verification/FR-1235` (change `derive-a-products-tests-from-its-declarations`), saw `Doc.update/missing_row` expect `:not_found` and get `{:invalid, :title}` ("has already been taken") on a sound resource. The example then tests the identity, not the missing row, and a product with an eager identity gets a red derived example it cannot fix.

## What Changes

- A derived example's `given` rows take their identity attributes unique to the example, as `Given.seed/3` already does for an unset identity (`packages/lagrange_resource/test_kit/lagrange/test_kit/examples/given.ex:136`), also when the base draw names them (verification/FR-1403).
- The base still runs first; only the example's rows change.

## Non-Goals

- Running the base in its own process; the base-first order of `verification/FR-059` stays.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds verification/FR-1403.

## Impact

- `lagrange_resource`: `Lagrange.Examples.Given` and `Derive.values/2`.

## Consumers

- RESHER: `lib/resher/inventory/warehouse.ex` (`resher@2db917e6`) declares identities a domain suite over the inventory domain would seed twice.
- Lagrange: `packages/lagrange_resource/test/lagrange/examples/constraint_refusals_test.exs` narrows its sound-resource run to the refusals because of this collision.

Cost: one change to how a derived example seeds.
Escape hatch: `skip:` drops an action from the suite.
