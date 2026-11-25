# SCR-003: coding-loop/FR-301 faults the running run that coding-loop/FR-381 keeps and resumes

Status: proposed

Recommended: accept; the lapse sweep reaps the loop and leaves its running run to the pass of `coding-loop/FR-381`.

<!-- Written by the agent that detected the problem (lane livefix-1125, task 3.1). -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-301`
Iterations affected: 1 (lane/livefix-1125, tasks 3.1 and 3.2)
Cost to date on this criterion: $0.00

## Current text

> fault each running run with the reason `owner died`;
> finish the loop `failed` with the event `reaped` naming the holder and
> the last renewal;

## Why the loop cannot satisfy it

`coding-loop/FR-381` landed after this text: `Lagrange.Loop.Reap` keeps a
dead loop's running run under its ref, parks it on an orphan ask and the
watch resumes it once (`packages/lagrange_loop/lib/lagrange/loop/reap.ex`,
`orphaned/2`). A run faulted first is `failed`, which no answer resumes, so
the kept work waits on a person. The event kind `reaped` is also taken:
`Watch.ran/3` reads each `reaped` event's `task_run_id` and `orphaned` to
hold a change on its orphan ask. Tasks 3.1 and 3.2 also stand on the leases
of task 2.1 (SCR-002).

## Fault layer

Spec

## Proposed replacement

> keep nothing and fault nothing of a run that `coding-loop/FR-381` parks:
> its pass keeps the run's diff under its ref and resumes it once; fault
> with the reason `owner died` only a running run that pass does not park;
> finish the loop `failed` with the event `lease_lapsed` naming the holder
> and the last renewal;

## Behavior change?

**YES**

A lapsed loop's run is resumed once, as an orphaned loop's run is today.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml: unchanged
- [ ] specs/coding-loop/spec.md (`coding-loop/FR-301`, its S2: the run is `waiting` on the orphan ask)
- [ ] design.md (D6)
- [ ] tasks.md (3.1)

## Alternatives considered

- Drop FR-381's resume. Rejected: it landed to keep the work of a killed unit.

## Decision

By:
Date:
Rationale:
