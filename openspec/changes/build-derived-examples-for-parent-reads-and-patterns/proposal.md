## Why

Axonn pinned Lagrange d1bafc0b7d on 2026-12-07. Since then, Axonn's derived domain suites cannot build three kinds of action, and each one now needs a companion written by hand. The kit gets these wrong, not the products (`## Evidence`):

1. **A read keyed by its parent finds nothing.** `Lagrange.Examples.Generated.given/2` (`packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex:285`) seeds each required parent and the action's row separately. The row gets parents of its own. `references/2` points the input's `variant_id` at the seeded parent, but the row belongs to a different parent. So the derived `:ok` base of `Variant.Edit.for_variant`, `Variant.PersonEdit.for_variant` and every read like them returns `[]`. The `another_tenant` control then fails, because the member's own read finds no row.
2. **`match:` strings cannot be built.** `ungenerable/2` (`packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex:386`) and `unseedable/1` (`packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex:338`) mark every action as unbuildable when it accepts, or seeds an identity on, a string attribute with a `match:` constraint. Axonn has 33 such actions in `Axonn.Design` alone, on Template `slug`, TemplatePage `path`, MailTemplate `locale` and TemplateRevision `digest`. Each one fails `Unchecked` until someone writes a companion by hand.
3. **The default examples product cannot build `:operator`.** `Lagrange.Platform.TestSupport.ExamplesProduct.actor(:operator, _)` (`packages/lagrange_kernel/test_kit/lagrange/test_kit/examples_product.ex:36`) seeds `Lagrange.Operators.Operator` through `Ash.Generator` with a random `house_tenant_id`, and `operators_house_tenant_id_fkey` refuses it. `Verifiers.Paths` requires an `:operator` example on every companion of an `OperatorAccess` resource. So no product on the default examples product can write one. Axonn works around this with its own `Axonn.TestSupport.ExamplesProduct`.

## Evidence

- Axonn `hotfix/main-reds-1209`, 2026-12-09: `apps/axonn/test/axonn/design/domain_test.exs` and `variant_domain_test.exs` name 33 `Axonn.Design` actions and 4 `Axonn.Design.Variant` actions as not built on a `match:` pattern, and 7 Variant reads whose `another_tenant` example fails with "the same read as the row's own member found no seeded row".
- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex` on cf626e332e: `unseedable/1` (line 338) and `ungenerable/2` (line 386) mark every `match:` string as unbuildable; `given/2` seeds the row's parents apart from the input's.
- `packages/lagrange_kernel/test_kit/lagrange/test_kit/examples_product.ex` on cf626e332e: `actor(:operator, _)` seeds an operator whose `house_tenant_id` no tenant holds.

## What Changes

- The derived base row of an action that reads or acts by a parent key is seeded under the same parent that the input names.
- The kit draws strings that match a `match:` pattern for the regular subset that StreamData can express. A pattern outside that subset is named as unbuildable, with the construct that blocked it.
- The default examples product builds `:operator` through `Lagrange.Operators`, so the operator holds a real house tenant.

## Capabilities

### Modified Capabilities

- `verification`: derived examples cover parent-keyed reads and patterned strings, and the default product builds an operator.

## Non-Goals

- A per-resource value override for patterns outside the drawable subset.
- Generic actions, which state no tenant, policy or transition to derive; they keep needing written examples.

## Metric

- Actions a product's derived suites name as not built for a `match:` pattern or a parent-keyed read: 44 in Axonn on 2026-12-09; target 0.

## Impact

- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex`, `generator.ex` and `given.ex`.
- `packages/lagrange_kernel/test_kit/lagrange/test_kit/examples_product.ex`.
- Products: actions that are unbuildable or failing today start running derived examples. Once this lands, Axonn can delete `Axonn.TestSupport.ExamplesProduct` and the four Variant companions written on 2026-12-09 (hotfix/main-reds-1209), or keep the companions as written examples.

## Consumers

- Axonn: `apps/axonn/test/axonn/design/domain_test.exs` and `variant_domain_test.exs` carry dated skips citing FR-9150 and FR-9151 (owner @maxsvargal, until 2027-01-08); they are removed on the pin raise that brings this change.
  - Cost: newly built bases may surface real findings on the pin raise.
  - Escape hatch: `skip:` with a reason, as today.
- Axonn: `apps/axonn/test/support/examples_product.ex` exists only for FR-9152 and is deleted on that raise.
- Reelsberry: any `match:` attribute or parent-keyed read in its derived suites starts running.
