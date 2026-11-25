# SCR-002: `LagrangeTestKit.Laws`, the case scope and the hand-lines task are shared with `derive-a-products-tests-from-its-declarations`

Status: accepted

Recommended: accept; one `LagrangeTestKit.Laws` module holds both this change's `use LagrangeTestKit.Laws, domains:` (`testing/FR-1267`) and the sibling's `assert_laws/2` (`testing/FR-1264`); the scope of `testing/FR-1269` is built by the sibling's `LagrangeTestKit.Scope` (`testing/FR-1266`); the hand-lines ledger of `testing/FR-1272` widens the sibling's `mix lagrange_test_kit.hand_lines` (`testing/FR-1263`). Whichever lane lands second merges into the module the first one shipped, and neither ships a second module of the same job.

## Trigger

Signature: overlap
Criterion: `testing/FR-1267/S1`, `testing/FR-1269`, `testing/FR-1272`
Iterations affected: 0 (found while implementing task 1.1 in lane `derive2-1125`)
Cost to date on this criterion: $0.00

## Current text

This change's task 1.1:

> add `LagrangeTestKit.Kit` (callbacks of design decision 1), discovery
> among loaded modules, `use LagrangeTestKit.Laws, domains:` and the kits
> check.

The sibling draft's task 5.4 (`derive-a-products-tests-from-its-declarations`):

> Add `LagrangeTestKit.Laws.assert_laws/2` (D9).

The sibling's task 5.5 adds `LagrangeTestKit.Scope` with `as/2` and
`elsewhere/1`; this change's task 2.1 builds a `Lagrange.Scope` from tags
in the kit's `DataCase`. The sibling's task 6.1 adds
`mix lagrange_test_kit.hand_lines`; this change's task 9.2 widens it.

## Why the loop cannot satisfy it

Two lanes (`derive1-1125` for the sibling, `derive2-1125` for this change)
run side by side on 2026-11-25. Both name the same module,
`LagrangeTestKit.Laws`, in `packages/lagrange_test_kit/lib/lagrange_test_kit/laws.ex`.
The sibling's branch was not pushed when task 1.1 ran, so this lane could
not take the module from it. Without a rule for the merge, the second
lane either duplicates the module or drops the first lane's function.

## Fault layer

Task

## Proposed replacement

Task 1.1 keeps its text. Add under it:

> `LagrangeTestKit.Laws` is shared with the sibling's `assert_laws/2`
> (`testing/FR-1264`). The lane that lands second merges its function into
> the module the first one shipped; `use LagrangeTestKit.Laws, domains:`
> and `assert_laws/2` read the same kit discovery (`LagrangeTestKit.Kit`).

Task 2.1 and task 9.2 already say "needs the sibling's" scope or task;
add to 2.1: "the case scope is the sibling's `LagrangeTestKit.Scope`
(`testing/FR-1266`) fed from the tags; no second scope module".

## Behavior change?

**NO**

The requirements are unchanged; the note fixes where the shared code
lives.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] tasks.md (notes under 1.1 and 2.1)
- [x] none of specs/, contract.yaml

## Alternatives considered

- Rename this change's macro to `use LagrangeTestKit.Kits`. Rejected: the
  approved scenario `testing/FR-1267/S1` names `use LagrangeTestKit.Laws`.
- Wait for the sibling's branch before task 1.1. Rejected: lane
  `derive3-1125` waits on this change's stage 1, which lands alone.

## Decision

By: person (orchestrator under the owner's standing order; accept.sh of lane derive2d-1125)
Date: 2026-11-25
Rationale: the Recommended line. Downstream edits applied in the same commit; the merge itself is in the lane's commit before it: assert_laws/2 is on LagrangeTestKit.Laws and asks each kit, the resource half stays in lagrange_resource's test kit because lagrange_test_kit cannot read a resource's declarations, and the sibling's Lagrange.TestKit.Scope builds LagrangeTestKit.Scope.
