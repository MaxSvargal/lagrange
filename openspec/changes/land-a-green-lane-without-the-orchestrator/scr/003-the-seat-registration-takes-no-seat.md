# SCR-003: the after-landing seat registration waits for a seat or compiles, to write one line of the account's own list

Status: accepted

Recommended: accept; `lagrange-mix` runs `gatehouse.seat.install` in place on the build the tree has.

## Trigger

Signature: spec-gap
Criterion: coding-loop/FR-684
Iterations affected: 0
Cost to date on this criterion: `gatehouse.seat.install` took 576 to 600 s as an after-landing command on 2026-12-28

## Current text

No requirement of this change says where the shim runs an after-landing command.

## Why the loop cannot satisfy it

Under the shim the command waits for a lane-gate seat or compiles the live
checkout, though it only writes this account's own list of repositories.

## Fault layer

Spec

## Proposed replacement

A new delta `specs/deployment/spec.md`:

> ## ADDED Requirements
>
> ### Requirement: `deployment/FR-12263` - registering a seat repository takes no seat and compiles nothing
>
> `lagrange-mix` SHALL run `gatehouse.seat.install`, which writes this account's own list of repositories, at once in the caller's tree on the build that tree has, with no lane-gate seat, no fallback slot, no Mix build lock and no compile.
>
> #### Scenario: the seat registration takes no seat {#deployment/FR-12263/S1}
> - **GIVEN** every seat of the repository held and a build of Gatehouse in the caller's tree
> - **WHEN** `gatehouse.seat.install` runs through the shim
> - **THEN** it runs at once on that build, on this host, and exits with the task's exit

Contract entry: `deployment/FR-12263/S1` in `test/loop_host_mix_local_test.exs` (`lagrange_host`).

## Behavior change?

**YES**

The command starts at once and no longer compiles.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [x] tasks.md (task 3.3)
- [x] tests for deployment/FR-12263/S1
- [ ] contract.yaml, by the person's approval

## Alternatives considered

A longer limit for the command: rejected, it still takes a seat from a gate run.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: The registration writes one line of the account itself, so it needs neither a seat nor a compile. The radius is contained; the row of the contract stays with a person.
