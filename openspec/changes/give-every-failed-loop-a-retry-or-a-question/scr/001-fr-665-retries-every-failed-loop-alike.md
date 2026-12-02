# SCR-001: FR-665 retries every failed loop alike, once by default, where FR-570 retries by class twice

Status: accepted

Recommended: accept; `coding-loop/FR-665` reads the class of `coding-loop/FR-570`, retries each class by its own rule, and `failed_retries:` defaults to 2.

<!-- Written by the lane implementing give-every-failed-loop-a-retry-or-a-question. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-665` (its default and `S3`) against `coding-loop/FR-570`
Iterations affected: task 1.1
Cost to date on this criterion: $0.00

## Current text

> the watch SHALL start the change again, from that loop's branch when it
> exists, once the base moved past the loop's commit or
> `failed_retry_hours:` (default 6) passed since the loop ended, whichever
> comes first. It SHALL do so at most `failed_retries:` (default 1) times in
> a row

## Why the loop cannot satisfy it

`coding-loop/FR-570` retries a `transient` loop after a backoff of 10
minutes doubled up to 60, at most `failed_retries:` times with default 2,
and parks a `merits` loop with an orchestrator item. `coding-loop/FR-665`
gives every failed loop the moved-base-or-hours rule and default 1. One key
cannot default to both 1 and 2, and a transient loop cannot wait both 10
minutes and 6 hours.

## Fault layer

Spec

## Proposed replacement

The MODIFIED `coding-loop/FR-665` in `specs/loop-watch/spec.md` of this
change: the watch reads the class of `coding-loop/FR-570`; a `transient`
loop retries after FR-570's backoff, a `merits` loop on a moved base or after
`failed_retry_hours:` with FR-570's orchestrator item open while it waits;
each class at most `failed_retries:` (default 2) times in a row; past them a
`transient` change keeps the orchestrator item and a `merits` change one
person item `failed:CHANGE:LOOP`.

## Behavior change?

**YES**

A transient failure restarts within 10 to 60 minutes instead of on a moved
base or after 6 hours, and every change gets two retries per class by
default instead of one.

## Blast radius

contained
Capabilities affected: coding-loop (the `loop-watch` spec)

## Downstream regeneration required

- [x] specs/loop-watch/spec.md: MODIFIED `coding-loop/FR-665` (text, `S3`), based on the delta of `free-the-loop-from-idle-waits`, which archives first
- [x] tasks.md: task 1.1's note
- [x] code: `failed_retries:` default 2 in `Lagrange.Loop.Config` and `Lagrange.Loop.Failures`
- [ ] tests: `watch_failed_retry_test.exs` "the retry settings default to one try after six hours" (2), its "retries used up" test (S3, now `failed_retries: 1` in its config), and `loop_health_test.exs` "health defaults" (`failed_retries: 2`) (orchestrator, person commit under test_integrity)

## Alternatives considered

- Keep default 1 and make FR-570 say 1. Rejected: a second transient
  failure (an OOM kill under load) is common, and a person item after one
  retry asks a person about a fault the platform can repair.
- Park `merits` loops with no retry. Rejected: a moved base often carries
  the fix, and FR-665's retry on it costs one run.

## Decision

By: orchestrator (standing grant item 12, contained)
Date: 2026-12-03
Rationale: FR-665 becomes class-aware with `failed_retries` default 2, in agreement with FR-570.
