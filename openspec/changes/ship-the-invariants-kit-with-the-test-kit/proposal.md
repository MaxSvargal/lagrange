## Why

`Lagrange.TestKit.Laws.assert_laws/2` (`testing/FR-1264`, change `derive-a-products-tests-from-its-declarations`) runs each declared invariant's property through `Lagrange.Resource.Test.Invariants` (`packages/lagrange_resource/test_kit/lagrange/test_kit/laws.ex:27`). That kit sits in `test/support` (`packages/lagrange_resource/test/support/lagrange/resource/test/invariants.ex:4`), which `lagrange_resource` compiles only when it is the project under test (`packages/lagrange_resource/mix.exs:31`, `packages/lagrange_resource/mix.exs:34`). In a product the module is never loaded, so `assert_laws/2` fails every invariant as having no property (`packages/lagrange_resource/test_kit/lagrange/test_kit/laws.ex:89`), and a product that declares an invariant cannot prove it.

## What Changes

- The invariants kit moves from `test/support` into `lagrange_resource`'s `test_kit/`, beside the examples kit. Its module name and its `use` stay (`testing/FR-928`).
- Its fixture resources (`InvariantFixtures`) stay in `test/support`; the kit takes the tenant and the inputs as it does today.
- A product's `assert_laws/2` runs each invariant's property (testing/FR-1541).

## Non-Goals

- Changing what the property checks (`testing/FR-1050`).
- Moving the transitions kit, which `ship-conformance-kits-with-dsl-packages` moves.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds testing/FR-1541.

## Impact

- `lagrange_resource`: `Lagrange.Resource.Test.Invariants` moves to `test_kit/`; its `test_kit.snapshot` grows.

## Consumers

- RESHER: `test/resher/inventory/single_warehouse_property_test.exs` (`resher@2db917e6`) checks by hand a rule an invariant states; `190-derive-tests-from-declarations` runs `assert_laws/2` over its domains.
- Lagrange: `packages/lagrange_test_kit_web/test/lagrange/test_kit/invariants_reach_test.exs` runs it from a dependent, as `packages/lagrange_kernel/lib/lagrange/platform_invariant_reconciler.ex` reconciles the invariants of every loaded package's resources at run time.

Cost: one moved module and its compile guard.
Escape hatch: a product passes `invariants:` with its own kit module name, or does not call `assert_laws/2`.
