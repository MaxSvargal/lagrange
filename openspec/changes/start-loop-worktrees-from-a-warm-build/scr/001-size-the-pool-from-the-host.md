# SCR-001: the pool's "seat budget" names a change that does not size the pool

Recommended: accept the replacement below; behaviour NO.

Status: accepted
Covers: openspec/changes/start-loop-worktrees-from-a-warm-build/design.md

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-447`
Iterations affected: 0 (found on 2026-11-19, when twelve loops waited a day for 4 slots)
Cost to date on this criterion: $0.00

## Current text

> The pool is `_loop/slots/<n>`, `n` from 1 to the
> pool size, the size capped by the host's measured seat budget
> (`budget-each-loops-machine-share`).

and, in `coding-loop/FR-447`:

> sized by the host's seat budget

## Why the loop cannot satisfy it

`budget-each-loops-machine-share` sizes cgroup slices, disk quotas and
Gatehouse's gate slots (`testing/FR-1105`); it never sizes the loop's
warm-slot pool. The code took the profile's `slots`, else its `lanes`
(`packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:256`), so the
"seat budget" was a constant written by the converge. On the loop host it
was 4 on 16 cores and 32 GB.

## Fault layer

Design

D2 pointed at a change that owns a different budget. The requirement's
words "sized by the host's seat budget" stay true once a rule defines the
budget.

## Proposed replacement

> The pool is `_loop/slots/<n>`, `n` from 1 to the
> pool size, the size derived from the host by `coding-loop/FR-581`
> (`size-the-warm-slot-pool-from-the-host`), with the profile's `slots`
> as a cap.

`coding-loop/FR-447` is unchanged; `coding-loop/FR-581` defines its
"seat budget".

## Behavior change?

**NO**

Text only. The derived size and the cap are the behaviour of
`size-the-warm-slot-pool-from-the-host`, which depends on this change.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md
- [x] design.md (D2's sentence above, applied)

## Alternatives considered

- Add the derived size to `coding-loop/FR-447` here. Rejected: the
  change is six tasks in, and the size needs a measured peak, a status
  line and a converge refusal of its own.
- Leave D2 as written. Rejected: a reader follows it to a change that
  does not size the pool, which is how the constant stood.

## Decision

By: person (orchestrator, standing permissions 1 and 13)
Date: 2026-11-19
Rationale: accepted as proposed; text only, D2 now names the rule that sizes the pool, FR-447 unchanged.
