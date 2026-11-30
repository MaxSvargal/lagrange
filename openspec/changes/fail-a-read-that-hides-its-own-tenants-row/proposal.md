## Why

`make-the-test-kits-catch-a-products-faults` task 7.1 maps RESHER's ten faults of 2026-11-06 to the kit's scenarios. Fault 7, "the labels' read policy lets strangers through" (`resher@577cce874476:openspec/changes/151-move-onto-lagrange-platform/design.md:362`), maps to none, and that change's `scr/002-fault-7-has-no-scenario-that-fails.md` asks for this rule.

- RESHER's test that caught fault 7 asserts that each company reads exactly its own rows (`resher@577cce874476:test/resher/extensions/tenant_isolation_test.exs:408`). The record says the first version of the fault, a read that bypasses the tenant, was not caught even by that test, because the row policy closed the leak, so the fault was replaced (`resher@577cce874476:openspec/changes/151-move-onto-lagrange-platform/design.md:367`). The replaced fault left the company's own rows unread.
- The kit's helper takes such a read as skipped, not failed: a read that does not reach its own tenant's row becomes `{:skipped, resource, ":read does not reach its own tenant's row"}` (`lagrange@61469e52a:packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:362`, reason built at `lagrange@61469e52a:packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:366-368`), and the run passes when any other action was checked.
- The kit's own fixture shows it: `KitTest.StrangersOrder`, whose read policy admits only another tenant's rows (`packages/lagrange_test_kit/test/support/attribute_tenants.ex:121-155`), is listed as skipped and the helper passes (`lagrange@61469e52a:packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs:104-113`).

A skipped read is printed and nothing more. A product whose read policy hides its own rows from the people it is for is told nothing that fails.

## What Changes

- **A read that hides its own tenant's row fails.** When a read action run for tenant A with A's scope does not return A's seeded row, the helper fails naming the resource and the read, with the two remedies: pass `scope:` with an actor the policy admits, or name the resource in `skip:` with a reason (`testing/FR-296`, new `S6`).
- Update and destroy actions that do not reach their own row stay skipped, as today: an update's generated input or a destroy's policy can refuse for reasons the helper cannot tell from a fault.
- `KitTest.StrangersOrder`'s test moves from "listed as skipped" to "fails", and gains a case that `skip:` still lists it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-296` gains a sentence and `S6`.

## Impact

- `lagrange_test_kit`: `LagrangeTestKit.TenantIsolation` (`verdict/4` and the failure text), its moduledoc and CHANGELOG.
- Products: a suite whose skipped list holds such a read turns red until it passes `scope:` or names the resource in `skip:`. That is the fault this change surfaces.

## Non-Goals

- Per-action `skip:` entries. `skip:` names a resource, as today.
- The tenant-required helper (`testing/FR-1086`), which already fails on any read that answers without a tenant.

## Consumers

- Generated apps: `packages/lagrange_gen/usage-rules.md` tells every generated app to prove its tenants with one `assert_isolated/2`, which today passes over a read whose policy hides the tenant's own rows.
  - Cost: none for a generated resource, whose read reaches its own rows.
  - Escape hatch: `skip:` with a reason, or `scope:` with an actor the policy admits.
- RESHER: `resher@0586cedac9bc:openspec/changes/207-move-tests-onto-lagrange-test-kit/tasks.md:30` moves its tenant isolation helper and its 9 files onto `assert_isolated/2`; without this rule, fault 7's test is lost in the move.
  - Cost: a read its fixtures cannot reach turns red until named in `skip:`.
  - Escape hatch: `skip:` with a reason, or `scope:`.
