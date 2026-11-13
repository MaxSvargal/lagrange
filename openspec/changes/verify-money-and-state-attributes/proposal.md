## Why

Two mistakes in a resource's attributes cost a business money or trust, and neither is visible to a reader of the declaration:

- A money or quantity stored as a `:float` rounds, and a total that is off by a cent has no cause anyone can find. A money stored as a bare integer under a name like `total` leaves the unit (cents, or a tenth of a unit) to whoever reads it next.
- A `:state` or `:status` attribute with a list of values and no state machine lets any action set any value, so the legal order of states is a convention kept in people's heads.

Lagrange already has `Lagrange.Resource.Verifiers.StateGuard`, which compares a guard with its transitions (`agents/FR-262`), but it only runs where a state machine exists, so it cannot see the resource that has none. The first consumer, RESHER, found one such resource and no float amounts on 2026-11-14, and wants both rules held for every future resource, before accounting and documents arrive.

## What Changes

- A new Spark extension `Lagrange.Resource.AttributeRules` that a product's resource wrapper adds. It carries two verifiers and one section.
- `AmountTypes` fails the build of a resource with a `:float` attribute, and of a resource with an `:integer` attribute whose name ends in a configured amount suffix (`_amount`, `_sum`, `_price`, `_cost`, `_qty`, `_quantity` by default), unless the section declares it with `allow_integer`.
- `StateMachineOnly` fails the build of a resource with an attribute named `state` or `status` that has a closed value list (`one_of`) and no state machine, unless the section declares it with `allow_state`.
- The section `attribute_rules` holds `money_types` (modules accepted for money, empty by default), `amount_suffixes`, and the entities `allow_integer` and `allow_state`, each with a required reason.

## Non-Goals

- Adopting the extension in Lagrange's own resources. `Lagrange.Billing` stores money as integer minor units under names like `amount`, which is a legitimate unit choice; adopting would add an `allow_integer` per attribute and is its own change.
- Choosing the product's money type. The platform accepts the modules a product lists and depends on none.
- A rule for `Decimal` scale or rounding.
- Replacing `StateGuard`. It checks a guard against transitions; this checks that a machine exists.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-256` (no float amounts, no unnamed integer money) and `platform/FR-257` (a state attribute needs a state machine).

## Impact

- `packages/lagrange_resource`: `Lagrange.Resource.AttributeRules` and two verifiers under `Lagrange.Resource.Verifiers`.
- Products: a resource wrapper that does not list the extension sees no change.

## Consumers

- RESHER: `lib/resher/resource.ex` is the one wrapper every RESHER resource uses; it lists the extension once and every resource gets both rules.
- Lagrange billing: `packages/lagrange_billing/lib/lagrange/billing/credit_purchase.ex` holds integer `total_cents` and `list_amount` and a bare `state` atom; a product that adopts the rules declares them with `allow_integer` and a reason.

Cost: one extension, one section, two verifiers.
Escape hatch: a resource declares `allow_integer` or `allow_state` with a reason, and a product that does not add the extension is unchanged.
