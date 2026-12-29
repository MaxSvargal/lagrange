# SCR-004: an after-landing command a signal ended is never finished, and each cut opens an item

Status: accepted

Recommended: accept; a cut run leaves the head unrecorded, so the next tick finishes it.

## Trigger

Signature: spec-gap
Criterion: coding-loop/FR-684
Iterations affected: 0

## Current text

> the watch SHALL [...] run each command in order in the repository's checkout, record one `after_landing` event per command [...] and then record the head. A command that fails SHALL open one inbox item

## Why the loop cannot satisfy it

On 2026-12-29 `mix gatehouse.seat.install` ended with exit 143 after 234 s.
The head was recorded, so nothing ran the command again before the next
landing and the seats kept the old scripts, while the item asked a person to
do what the next tick can.

## Fault layer

Spec

## Proposed replacement

After "and then record the head" add:

> When a signal ended a command (exit 137 or 143), the watch SHALL NOT record the head, so its next tick runs the commands again. The first such end in a row SHALL open no item; the second SHALL open the command's one keyed item.
>
> #### Scenario: a cut command is finished by the next tick {#coding-loop/FR-684/S3}
> - **GIVEN** `after_landing: [["c1"]]` where `c1` is ended by TERM at its first run
> - **WHEN** the watch ticks twice at A
> - **THEN** `c1` ran twice, the head is recorded after the second run and no item opened

Contract entry: `coding-loop/FR-684/S3` in `test/lagrange/loop/after_landing_test.exs` (`lagrange_loop`).

## Behavior change?

**YES**

A cut command runs again at the next tick, and one cut alone raises no alert.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] the requirement's text and scenario in the change's spec delta
- [x] the test, landed with lane lghand-1229
- [ ] contract.yaml, by the person's approval

## Alternatives considered

A longer limit: rejected, the limit is already an hour and the cut came from outside. An alert per cut: rejected, there is nothing for a person to do.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: a cut says nothing about the command; the next tick can finish it, and two cuts in a row still reach a person. Contained: one watch step of coding-loop (standing grant 12).
