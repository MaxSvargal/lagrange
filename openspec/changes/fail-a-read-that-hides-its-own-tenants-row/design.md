## Context

`LagrangeTestKit.TenantIsolation.assert_isolated/2` seeds a row in tenant A, runs each read, update and destroy for A with the policies binding the run's role, and for B with the role exempt. `verdict/4` turns the pair into checked, leak or skipped. A read that does not reach A's row for A is skipped with the reason ":read does not reach its own tenant's row".

## Evidence

MEASURED 2026-11-24 on 130.17.17.61, as dev2, on Lagrange main 61469e52a and RESHER commit 577cce874476:

- `lagrange@61469e52a:packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:362`: `{{:ok, false}, _other} -> {:skipped, resource, unreached(resource, action, enforced)}`; `unreached/3` at `lagrange@61469e52a:packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:366-368`.
- `lagrange@61469e52a:packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs:104-113` asserts that `KitTest.StrangersOrder` is listed as skipped and the run returns; its policy admits only another tenant's rows (`packages/lagrange_test_kit/test/support/attribute_tenants.ex:146-154`).
- RESHER's record of the kit experiment, row 7 (`resher@577cce874476:openspec/changes/151-move-onto-lagrange-platform/design.md:362`), and the note that the first version of fault 7 was replaced because the row policy closed the leak (`resher@577cce874476:openspec/changes/151-move-onto-lagrange-platform/design.md:367`). The catching test compares each company's rows with its own (`resher@577cce874476:test/resher/extensions/tenant_isolation_test.exs:408`), so the replaced fault left own rows unread.
- `assert_isolated` callers in the tree: the kit's own tests only (`git grep -l assert_isolated -- '*.ex' '*.exs'`: 6 files, all under `packages/lagrange_test_kit`). No other package's suite changes outcome.

## Decisions

### D1. Fail a read that hides its own row; keep update and destroy skipped

In `verdict/4`, a read action whose own-tenant run answers without the seeded row becomes `{:hidden, resource, action}`. The run fails listing every hidden read with the remedies (`scope:` with an actor the policy admits, or `skip:` naming the resource with a reason), after the leak check, so a leak is still reported first. An update or destroy that does not reach its row stays skipped: its generated input or its own policy can refuse for reasons the helper cannot tell from a fault.

- Rejected: a printed warning. That is today's skipped line, which a suite never fails on.
- Rejected: per-action `skip:` entries. `skip:` names a resource today; a product can narrow the proof with `resources:`.

### D2. The answer to SCR-002

`make-the-test-kits-catch-a-products-faults/scr/002-fault-7-has-no-scenario-that-fails.md` proposes this rule as a replacement text of `testing/FR-296`. A spec change request on an approved change edits its spec only at the person's word, so the rule is carried here as a draft that depends on that change, with the whole of `testing/FR-296` as that change modifies it plus one sentence and `S6`.

## Risks / Trade-offs

- [A product read with a required argument the helper fills with a value that matches no row is reported as hidden] -> the remedy names `skip:`; the kit's own argument reads (`KitTest.Order` `:by_number`) still reach their row, which task 1.1 checks by running the selection suite.
- [Archive order] -> this delta copies `testing/FR-296` from the approved change's delta. If that change archives first, this delta is already on its text; if not, this change waits on it (`depends_on`).
