# SCR-001: `answer --unit` would start the run that coding-loop/FR-461 says an answer never starts

Status: proposed

Recommended: accept; `answer` takes no `--unit`, and `coding-loop/FR-662/S1` grades the unit the watch delivers the answer in, which carries the same properties.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-662/S1`
Iterations affected: 0 (lane/unitfix-1125, read while coding task 1.1)
Cost to date on this criterion: $0.00

## Current text

> Every unit Lagrange starts for a loop run or an answer SHALL be started with `--collect`, `SuccessExitStatus=10 12 16` and the reap `ExecStopPost`, and `mix lagrange.loop run` and `answer` SHALL take `--unit` to start in such a unit.

## Why the loop cannot satisfy it

`coding-loop/FR-461` (`hand-an-answer-back-to-the-watch`, approved, its code on
main) says `mix lagrange.loop answer RUN TEXT` "SHALL return without starting
the run", and `coding-loop/FR-462` starts the delivery from the watch, within
the room the limit of loops leaves, in the unit `lagrange-answer-<run8>`
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex`, `start_delivery/3`).
An `answer --unit` that starts a unit at once starts the run and takes no
room into account. The blocking hand-run answers this change was written
against on 2026-11-21 are gone: an answer holds no unit of its own.

## Fault layer

Spec

Both texts are approved and code of either breaks the other.

## Proposed replacement

> Every unit Lagrange starts for a loop run or an answer SHALL be started with `--collect`, `SuccessExitStatus=10 12 16` and the reap `ExecStopPost`, and `mix lagrange.loop run` SHALL take `--unit` to start in such a unit.

> #### Scenario: a delivered answer's unit ends clean {#coding-loop/FR-662/S1}
> - **GIVEN** a stub `systemd-run` recording its arguments and a run whose answer is recorded
> - **WHEN** the watch ticks
> - **THEN** the arguments of the unit `lagrange-answer-<run8>` hold `--collect`, `SuccessExitStatus=10 12 16` and the reap

## Interim

Lane unitfix-1125 built `SuccessExitStatus` on every unit the watch starts
(loop runs and answer deliveries) and `run --unit`; the test of the proposed S1
is in `watch_unit_success_test.exs` without the scenario tag. Task 1.1 stays
open until this request is decided.

## Behavior change?

**YES**

`answer` does not take `--unit`. No command that exists today changes.

## Blast radius

contained
Capabilities affected: loop-watch

## Downstream regeneration required

- [ ] specs/loop-watch/spec.md (the requirement sentence and S1)
- [ ] tasks.md (task 1.1 without `answer`, its tick)
- [ ] tests for coding-loop/FR-662/S1 (the tag on the delivery test)

## Alternatives considered

- `answer --unit` records the decision and starts the delivery unit itself. Rejected: it steps around the room of `coding-loop/FR-462/S1`, so a burst of answers passes the limit the owner set.
- `answer --unit` accepted and ignored. Rejected: a switch that does nothing misleads the caller.

## Decision

By:
Date:
Rationale:
