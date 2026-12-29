# SCR-001: a row's own forward beside a fleet is both kept (FR-1529/S3) and removed (FR-2302)

Status: proposed

Recommended: FR-2302 wins for a product the fleet places on the host: the row's own `forward` is replaced by the fleet's next holder (or dropped at the chain's end) and the converge names the removed URL; FR-1529/S3 is narrowed to a row of a product the fleet does not place on the host. Implemented that way on `lane/lghost-1211`.

## Trigger

Signature: contradiction
Criterion: deployment/FR-1529/S3, deployment/FR-479/S1, deployment/FR-2302/S1, deployment/FR-2302/S2
Iterations affected: lane lghost-1211, task 1.1
Cost to date on this criterion: $0.00

## Current text

> `deployment/FR-1529/S3`: GIVEN the fleet of S1 and a `lagrange` row that sets its own `forward`; WHEN the rows are derived and the hook rendered; THEN the row is unchanged, without `forward_hold`, and the hook forwards to its URL with hold 1

> `deployment/FR-2302`: The generated `post-receive` SHALL forward every head and tag to exactly that list. The converge SHALL print the list per mirror and SHALL remove, with a printed line naming it, a forward target the fleet did not derive.

## Why the loop cannot satisfy it

In FR-1529/S3 the fleet places `lagrange` on `dev` and derives `check` as its next holder; the row's own URL is not a fleet host. FR-1529/S3 keeps the row unchanged and its hook forwards to the row's URL (and so never to `check`), which is the very defect of 2026-12-09 that FR-2302 fixes (the primary forwarded to a hand-set dev1 URL and never to the CI mirror). FR-2302/S1 requires the hook to forward to the next holder and no other host; the task's own fault injection ("keep a row's old forward URL beside the derived list") must be caught. Both cannot hold for the same row.

## Fault layer

Spec

FR-1529/S3 predates FR-2302 and was written when a row's own forward was the only way to reach a host outside the fleet.

## Proposed replacement

> `deployment/FR-1529/S3`: GIVEN the fleet of S1 and a `shop` row, a product the fleet does not place on `dev`, that sets its own `forward`; WHEN the rows are derived and the hook rendered; THEN the row is unchanged, without `forward_hold`, and the hook forwards to its URL with hold 1. A `lagrange` row's own `forward` is replaced by the fleet's (`deployment/FR-2302`).

## Behavior change?

**YES**

A row's own `forward` on a fleet product no longer reaches its URL; a public mirror reached that way (an estate `forward: [to: :public]` on a fleet product) stops being forwarded by that host. A person decides whether the fleet should name such a public target (a follow-up draft: a fleet `public:` per product, rendered as one more derived target).

## Blast radius

coupled
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/deployment/spec.md (FR-1529/S3 text in `forward-current-main-to-a-check-host`)
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for deployment/FR-1529/S3 (rewritten on the lane, `Test-Rewrite:` trailer)
- [x] tests for deployment/FR-479/S1 (its fleet no longer places `resher`, the row that keeps its own forward; the assertions are unchanged)

## Alternatives considered

- Union (the row's own URL beside the derived list): keeps FR-1529/S3 but leaves the dev1 forward of 2026-12-09 in place, the exact fault FR-2302/S1 and S2 must catch. Rejected.
- Keep the row's own URL only when it names no ssh host: GitHub and dev1 are both ssh URLs, so no rule tells a public mirror from a stale host. Rejected.

## Decision

By:
Date:
Rationale:
