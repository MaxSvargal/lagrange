# SCR-002: RESHER's fault 7 has no scenario that fails on it

Status: accepted

Recommended: accept; a proof that cannot reach its own tenant's row through a read fails unless the product names the resource in `skip:`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: task 7.1; `testing/FR-296`
Iterations affected: 1 (lane/lgkits-1124, 2026-11-24)
Cost to date on this criterion: $0.00

## Current text

> 7.1 Map each of RESHER's ten faults of 2026-11-06 to the scenario above whose oracle reproduces it, or to `proposal.md`'s Non-Goals for the five declaration-rule faults; verify no fault outside the Non-Goals is left without a scenario.

> A resource the helper cannot seed SHALL be reported as skipped, by name. (`testing/FR-296`)

## Why the loop cannot satisfy it

The ten faults are listed in RESHER's record of the experiment (RESHER
commit 577cce87, `openspec/changes/151-move-onto-lagrange-platform/design.md`,
the section on the test kit). Fault 7 is "the labels' read policy lets
strangers through". Its edit was deleted with the copy it was made in. The
record says the test that caught it compares each company's rows with the
rows it stored, that a first version of the fault (the read bypasses the
tenant) was not caught by that test because the database's row policy closed
the leak, and that the fault was then replaced.

Two readings of the replaced edit are possible:

1. The read policy reaches another tenant's row. `testing/FR-296/S3` fails on
   it.
2. The read policy admits only strangers, so the company's own row is not
   read. The company's own rows are then missing, which is what the RESHER
   test compares. The helper lists the read as skipped (`:read does not reach
   its own tenant's row`) and passes when it checked any other action.

The second reading is reproduced on a fixture
(`packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs`,
"a read whose policy hides its own tenant's row is listed as skipped, by
name"). No scenario of this change fails on it, so 7.1's verify step does not
hold for fault 7 as recorded.

## Fault layer

Plan

The design (D1) fails an empty proof, not a skipped one. Failing a skipped
read is a decision about `testing/FR-296` that this change's specs do not
hold.

## Proposed replacement

> A resource the helper cannot seed SHALL be reported as skipped, by name. A
> read that reaches no row of its own tenant SHALL fail the helper, naming the
> resource and the action, unless the caller names the resource in `skip:`
> with a reason.

with one scenario, "a read that hides its own tenant's row fails", whose
fixture is `KitTest.StrangersOrder`. Task 7.1 then maps fault 7 to it.

## Behavior change?

**YES**

A suite whose skipped list holds such a read turns red until the product
passes `scope:` with the actor the policy admits, or names the resource in
`skip:`.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/testing/spec.md
- [ ] tasks.md
- [ ] tests for the new scenario

## Alternatives considered

- Map fault 7 to `testing/FR-296/S3` as a leak. Rejected as a guess: the
  record supports the other reading at least as well.
- Leave the skip and have a product assert `%{skipped: []}`. Works today and
  catches the second reading, but a product that does not write it is told
  nothing beyond a printed line.

## Decision

Options:

- A. Accept the rule: a read that reaches no row of its own tenant fails the helper, naming the resource and the action, unless `skip:` names the resource; fault 7 maps to its scenario (recommended).
- B. Map fault 7 to `testing/FR-296/S3` as a leak (rejected above as a guess).
- C. Keep the skip and leave products to assert `%{skipped: []}`.

By: person
Date: 2026-11-26
Rationale: option A, as recommended, decided by the orchestrator under the owner's standing order of 2026-11-25 ("apply the recommended option of each open question as the owner's decision"). The rule is carried by the approved change `fail-a-read-that-hides-its-own-tenants-row` (its design D2), as `testing/FR-296/S6` over `KitTest.StrangersOrder`, not by an edit of this change's delta spec or contract: this change's `specs/testing/spec.md` and `contract.yaml` stay as approved. Task 7.1 already maps fault 7 to that scenario, and the test and code are on main (commit 5e0e9002d, `packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs:105`).
