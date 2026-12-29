# SCR-001: coding-loop/FR-599/S2 names a failed step `test`, and the lander's steps are `handback` and `prepush`

Status: accepted

Recommended: accept; S2 names the step `prepush`, the step whose test run fails.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-599/S2`
Iterations affected: 0 (found while implementing task 2.1)
Cost to date on this criterion: $0.00

## Current text

> #### Scenario: a returned lane opens one item {#coding-loop/FR-599/S2}
> - **GIVEN** the same intake and a mirror branch `train/y` whose proof fails at step `test`
> - **WHEN** the lander returns it and the watch ticks twice
> - **THEN** one inbox item names `train/y`, its head and step `test`, `train/y` is gone from the mirror, and the second tick opens no second item

## Why the loop cannot satisfy it

The lander of `coding-loop/FR-155` runs the gate steps `handback` and
`prepush` (`Gatehouse.OpenSpec.Land.Steps`), and a returned entry's land-log
outcome names the step that failed: `ready`, `rebase`, `handback`,
`prepush`, `merge`, `swap` or `base`. No step is named `test`: a failing
test is a finding of `prepush` ("test: 1 failure ..."). The intake reports
the outcome's step as logged, so S2 can only hold if the intake renamed the
lander's step, which would make the item disagree with
`mix gatehouse.land status`.

## Fault layer

Spec

The scenario names the failing check, not the lander step that ran it.

## Proposed replacement

> - **GIVEN** the same intake and a mirror branch `train/y` whose proof fails at step `prepush` with a test finding
> - **WHEN** the lander returns it and the watch ticks twice
> - **THEN** one inbox item names `train/y`, its head, step `prepush` and the finding, `train/y` is gone from the mirror, and the second tick opens no second item

## Behavior change?

**NO**

The item carries the step the land log records; only the example step name
in the scenario changes.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml (none; S2 stays)
- [ ] specs/landing/spec.md (S2's GIVEN and THEN)
- [ ] tasks.md (none)
- [ ] tests for `coding-loop/FR-599/S2` (already assert step `prepush` and the finding `test: 1 failure`)

## Alternatives considered

- Map `prepush` findings that start with `test:` to a step `test`: rejected,
  the item would name a step the lander's log and status never show.
- Add a `test` step to the lander: rejected, out of this change's scope and
  `prepush` already runs the tests.

## Decision

By: person (running ~/orch/landfix-work/accept.sh of lane landfix-1125)
Date: 2026-11-25
Rationale: as recommended; the requirement text now matches the behaviour carried from land/train-1121L-1122 and its tests; contained. Replacement text applied to the change spec.
