# SCR-001: a checkout of a repository the host gives no seats fails the daily sweep

Status: accepted

Recommended: accept; the sweep takes the lane gate's own answer that the repository has no seats.

## Trigger

Signature: spec-gap
Criterion: deployment/FR-583
Iterations affected: 0

## Current text

> It SHALL still exit 1 for a path it could not remove and for a `gc` that failed in a Mix project.

## Why the loop cannot satisfy it

`mix` in a checkout whose repository has no `lane-gate-REPO.env` exits 2 with
"has no lane-gate seats on this host". On the loop host `ash_sdui` is such a
checkout, so `lagrange-scratch@gate.service` failed at each run while nothing
was wrong with it.

## Fault layer

Spec

## Proposed replacement

Add:

> A checkout whose `gc` the lane gate refused because the repository has no lane-gate seats on this host SHALL be named in a notice-level line as skipped and SHALL NOT fail the sweep.
>
> #### Scenario: a repository without seats is skipped {#deployment/FR-583/S4}
> - **GIVEN** two Mix checkouts, one of a repository with no lane-gate seats
> - **WHEN** the sweep runs
> - **THEN** it exits 0, names that checkout as skipped and runs `gc` in the other

Contract entry: `deployment/FR-583/S4` in `test/loop_host_scratch_skip_test.exs` (`lagrange_host`).

## Behavior change?

**YES**

The sweep passes with a checkout it cannot gc for want of seats.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] the requirement's text and scenario in the change's spec delta
- [x] the test, landed with lane lghand-1229
- [ ] contract.yaml, by the person's approval

## Alternatives considered

A second reader of the seats' configuration in the sweep: rejected, the lane gate already answers.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: a repository the host gives no seats has nothing the sweep's gc could run; it is still named, and a gc that failed for another reason still fails the sweep. Contained: one host script (standing grant 12).
