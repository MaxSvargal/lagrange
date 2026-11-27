# SCR-004: coding-loop/FR-302 delays the retry that coding-loop/FR-273/S1 asks for in the same tick

Status: accepted
Covers: openspec/changes/keep-one-live-loop-per-change/tasks.md#4.1

Recommended: accept; the backoff counts only failed loops that the landed restart rules do not already pace.

<!-- Written by the agent that detected the problem (lane livefix-1125, task 4.1). -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-302`
Iterations affected: 1 (lane/livefix-1125, task 4.1)
Cost to date on this criterion: $0.00

## Current text

> After a loop of a change finishes `failed`, the watch SHALL NOT start
> another loop of that change before 10 seconds times 2 to the power of
> n minus 1 have passed since that finish

## Why the loop cannot satisfy it

`coding-loop/FR-273/S1` (landed): a failed unit, "WHEN the watch ticks THEN
the loop is `failed` ... and a new loop of C starts from the failed loop's
branch": the same tick finishes the loop and starts the next one.
`packages/lagrange_loop/test/lagrange/loop/watch_orphan_test.exs` (first
test, `coding-loop/FR-015/S4`) holds the same for an orphaned process. The
wait of 10 seconds forbids both.

The premise moved too. A change that fails "at once" is not restarted on
every tick any more: `Watch.ran/3` starts a failed change again only after
an orphan (at most 3), a platform crash (`coding-loop/FR-325`, 10 minutes
doubled), a hand-back (`coding-loop/FR-609`, one start) or a stop. With
`orphan_limit` 3, `coding-loop/FR-302/S1` ("the last three loops finished
`failed`" and a loop starts) and S2 (ten) can not start at all except by a
hand-back.

## Fault layer

Spec

## Proposed replacement

> After a loop of a change finishes `failed` and the change is handed back
> (`coding-loop/FR-609`), the watch SHALL NOT start another loop of that
> change before 10 seconds times 2 to the power of n minus 1 have passed
> since that finish, where n is the number of the change's loops in a row,
> newest first, that finished `failed`; the wait SHALL be capped at 5
> minutes. The restarts of `coding-loop/FR-273` and `coding-loop/FR-325`
> keep their own pace.

## Behavior change?

**YES**

Only a handed-back change waits.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml: unchanged
- [ ] specs/coding-loop/spec.md (`coding-loop/FR-302`; its S1 and S2 gain "and is handed back")
- [ ] design.md (D8)
- [ ] tasks.md (4.1)

## Alternatives considered

- Modify FR-273/S1 and FR-015/S4 to wait. Rejected: the first retry after a
  killed unit is what keeps the loop moving with no person.
- Withdraw FR-302. Reasonable: the landed rules already bound restarts.

## Decision

By: person
Date: 2026-11-25
Rationale: as recommended. It keeps the id `coding-loop/FR-302` that `queue-answers-for-the-supervised-loop` cites, where withdrawing it would leave that citation dangling.
