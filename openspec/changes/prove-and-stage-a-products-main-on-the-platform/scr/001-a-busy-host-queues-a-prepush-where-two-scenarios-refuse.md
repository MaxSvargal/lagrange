# SCR-001: `deployment/FR-361` queues a prepush on a busy host, but `deployment/FR-256/S3` and `deployment/FR-317/S1` still require a refusal

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: accept the replacement: `deployment/FR-256/S3` and `deployment/FR-317/S1` are superseded by `deployment/FR-361`, so a busy host queues the prepush and nothing is refused for want of a seat.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-361/S1`
Iterations affected: 1 (task 1.2)
Cost to date on this criterion: $0.00

## Current text

> **`deployment/FR-361`**: A run refused for want of a seat SHALL be queued, not refused.
>
> **`deployment/FR-256/S3`**: WHEN `lagrange-prepush BRANCH` runs while a `lagrange-prepush-*` unit of the account is active, THEN it exits non-zero naming the active unit and starts nothing.
>
> **`deployment/FR-317/S1`**: GIVEN `PREPUSH_SEATS=2` and two active prepush units that record no seat, WHEN a start arrives, THEN it is refused naming `all 2 seats` and `systemd-run` is not called.

## Why the loop cannot satisfy it

Both readings cannot hold for one host. `deployment/FR-361/S1` has a run
start when a seat frees after printing a queue id, while `FR-256/S3` and
`FR-317/S1` have the same start exit non-zero and start nothing. Task 1.2
resolved it for now by turning queue mode on only when
`lagrange_loop_prepush_queue` (`PREPUSH_QUEUE`) is set, so the refusal
survives wherever no queue is configured. That leaves two behaviors behind
one script and a requirement text that is wrong for one of them.

## Fault layer

Spec

The three texts were approved on their own; none of them is wrong alone.
They conflict where a host with a queue meets a busy seat.

## Proposed replacement

> `deployment/FR-256/S3` and `deployment/FR-317/S1` are superseded. With a
> queue configured, a start while every seat is held SHALL be enqueued and
> started when a seat frees, never refused. The refusal naming the running
> units remains only for a host with no queue configured.

## Behavior change?

**YES**

On a host with a queue, a start that was refused is now queued. A person
decides whether that is the wanted behavior for every account, not only the
RESHER row.

## Blast radius

coupled
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/deployment/spec.md (the two superseded scenarios)
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `deployment/FR-256/S3`, `deployment/FR-317/S1`, `deployment/FR-361/S1`

## Alternatives considered

- Keep the refusal and make `deployment/FR-361` queue only a product's
  prepush. Rejected as the recommendation: it leaves two start behaviors by
  repository and keeps a refusal the owner meets as a failure.
- Queue only when `PREPUSH_QUEUE` is set, as task 1.2 does now. Kept as the
  interim state; the text still contradicts itself.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; the living deployment/FR-256 and FR-317 (loop-host spec) still refuse a busy start while lagrange-prepush queues one when PREPUSH_QUEUE is set, so this change MODIFIES both to refuse only on a host with no queue configured and to enqueue otherwise; the code and the tests already behave so, and task 1.2's note says it.
