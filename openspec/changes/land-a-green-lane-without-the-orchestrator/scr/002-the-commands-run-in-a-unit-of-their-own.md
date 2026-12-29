# SCR-002: `coding-loop/FR-684` has the watch itself run the after-landing commands, so a slow one ends with the watch

Status: accepted

Recommended: accept; the watch starts the commands in a unit of their own, one per checkout, and the unit reads the newest base head.

## Trigger

Signature: spec-gap
Criterion: coding-loop/FR-684
Iterations affected: 0
Cost to date on this criterion: two cut runs on 2026-12-28 (events `after_landing` exit 143 at 17:15Z, exit 124 at 18:08Z)

## Current text

> the watch SHALL, at a tick whose base head differs from the head it last
> ran them at, run each command in order in the repository's checkout

## Why the loop cannot satisfy it

`mix gatehouse.seat.install` took 576 to 600 s. Run by the watch's own
process, such a command ends when the watch restarts, and the watch restarts
after a landing of loop code, which is when the command runs.

## Fault layer

Spec

## Proposed replacement

> the watch SHALL, at a tick whose base head differs from the head it last
> ran them at, start them in a unit of their own, at most one per checkout,
> and SHALL NOT wait for it; the unit SHALL read the base's head as it
> starts and run each command in order in the repository's checkout

New scenario:

> #### Scenario: a slow command holds no tick {#coding-loop/FR-684/S3}
> - **GIVEN** `after_landing: [["c1"]]`, a startable change, and a watch that starts its work in units
> - **WHEN** the watch ticks at A, and the base moves twice while the unit of `c1` runs
> - **THEN** the first tick starts the change and one unit, the later ticks start no second unit, and the unit records one `after_landing` event for the newest head

## Behavior change?

**YES**

A command no longer ends with the watch, and one is cut after an hour, not
after 600 s. Its event and its inbox item are unchanged.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] specs/landing/spec.md
- [x] tasks.md (task 3.2)
- [x] tests for coding-loop/FR-684/S3

## Alternatives considered

A longer limit in the watch's process: rejected, a restart of the watch
still ends the command.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: The commands after a landing run in a unit of their own, so a slow one no longer holds the watch of the loop. The radius is contained, the tests of both sides are in the branch.
