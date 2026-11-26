# SCR-002: coding-loop/FR-293 makes a waiting loop live, but nothing on main ever moves one out of waiting

Status: accepted
Covers: openspec/changes/keep-one-live-loop-per-change/tasks.md#2.1
Covers: openspec/changes/keep-one-live-loop-per-change/tasks.md#2.2
Covers: openspec/changes/keep-one-live-loop-per-change/tasks.md#2.3

Recommended: accept; a waiting loop holds its change only while one of its runs waits or runs, and the tick that finds none finishes it.

<!-- Written by the agent that detected the problem (lane livefix-1125, tasks 2.1 and 2.3). -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-293`
Iterations affected: 1 (lane/livefix-1125, tasks 2.1 to 2.3)
Cost to date on this criterion: $0.00

## Current text

> A loop is live while it is `running` or `waiting`: a loop parked on an
> ask still owns its change.

## Why the loop cannot satisfy it

On main `waiting` is a loop's last outcome. An answer resumes the task run
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `answer/4`), and no
code moves the loop row again after the run converges, is withdrawn or is
reaped. MEASURED 2026-11-25 on `lagrange_loop_dev1`:

| repository | waiting loops | of them with no waiting run |
|---|---|---|
| lagrange | 139 | 87 |
| resher | 35 | 23 |

The migration of design D5 would give each of those 110 loops a lease with
no expiry, oldest first, so their changes could not start again, and would
finish later loops of the same changes `failed` as duplicates (4 changes of
lagrange and 7 of resher hold more than one live loop by this definition).
That stops the loops rather than keeping one live.

Two further cases the text does not decide:

1. Several runs of one loop may wait at once, and `coding-loop/FR-462`
   delivers their answers side by side. The second delivery's `resume` would
   raise the epoch and fence the first one out.
2. `coding-loop/FR-524` withdraws a person-owned red and starts the change
   again while its old loop still reads `waiting`; the start would be refused.

`coding-loop/FR-293/S3` also needs the simulation world of
`coding-loop/FR-307` (`simulate-the-loop-with-a-fake-agent`, 0 of 8 tasks).

## Fault layer

Spec

## Proposed replacement

> A loop is live while it is `running`, or `waiting` with a task run that
> waits or runs. A `waiting` loop none of whose runs waits or runs SHALL be
> finished by the next watch tick with the outcome of its last run, and
> gives its keys back there; so does a withdrawal of its last waiting run.
> Deliveries of one loop SHALL run one at a time. The migration SHALL take
> keys only for loops live by this rule, newest first.

## Behavior change?

**YES**

110 of today's 174 waiting loops end at the first tick and hold nothing.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml (person): no row changes; scenarios for the settle and the one delivery at a time
- [ ] specs/coding-loop/spec.md (`coding-loop/FR-293`, two scenarios)
- [ ] design.md (D1, D5, D6)
- [ ] tasks.md (2.1 to 2.3, and the settle pass before the migration)

## Alternatives considered

- Keep the key only while `running`. Rejected: S5 exists so that a parked
  change is not started twice, which the watch holds today only through its
  own read of the store.
- Finish every old waiting loop in the migration. Rejected: 64 of them hold
  a run a person may still answer.

## Decision

By: person
Date: 2026-11-25
Rationale: as recommended. The migration takes keys newest first, so `coding-loop/FR-293/S4` now keeps the newer loop B and stops the older A.
