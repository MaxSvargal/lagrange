# SCR-001: the watch tick alone withdraws a run whose task is done on main

Status: proposed

Recommended: accept; `status` and `inbox` read and change nothing, so they answer in seconds.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-738`
Iterations affected: each `status` and `inbox` call
Cost to date on this criterion: over 100 s a call on the loaded loop host (2026-12-29)

## Current text

> At each tick, and in `status` and `inbox`, the loop SHALL read the
> task files of the change as they stand on the mirror's `main`

and in `coding-loop/FR-738/S2`:

> - **WHEN** `status` runs

## Why the loop cannot satisfy it

The watch does the same withdrawal at each tick, so the commands repeat it.
The design of `alert-an-undelivered-answer-and-a-slow-watch-tick` already
notes that `status` and `inbox` stop running the withdraw pass.

## Fault layer

Spec

## Proposed replacement

> At each tick the loop SHALL read the task files of the change as they
> stand on the mirror's `main`

and in S2:

> - **WHEN** the watch ticks

## Behavior change?

**YES**

With the watch stopped, a run whose task is done stays listed until the next
tick.

## Blast radius

contained
Capabilities affected: loop-watch

## Downstream regeneration required

- [ ] specs/loop-watch/spec.md

## Alternatives considered

- Keep the pass in both commands. Rejected: it is the slow part, and it adds
  nothing while a watch runs.

## Decision

By:
Date:
Rationale:
