# SCR-002: `coding-loop/FR-611` ends the claim of a lane that still works

Status: accepted

Recommended: accept the replacement: a landed head ends a claim only when its lane has ended or the claim's time has.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-611/S1`
Iterations affected: 0 (found on the loop host, 2026-12-28)
Cost to date on this criterion: $0.00

## Current text

> A claim whose `head` differs from its `base` and is reachable from the
> mirror's `main` SHALL count as none for every reader on every host, as a
> lapsed claim of `coding-loop/FR-344` does, with the reason `merged`

## Why the loop cannot satisfy it

A lane hands back each finished part and works on. When the orchestrator
lands such a hand-back, the claim's `head` is on `main` while the lane has
not committed again, so the claims of `lane/rs59h-1228` and
`lane/rs52d-1227` lapsed as `merged` and the loop could start the same
changes beside them. A landed head shows that the work landed, not that the
lane ended.

## Fault layer

Spec

## Proposed replacement

> A claim whose `head` differs from its `base` and is reachable from the
> mirror's `main` SHALL count as none, with the reason `merged`, once the
> report of its lane in the host's `lane_reports` ends the lane (its last
> marker is `NAME-DONE`, `NAME-FAILED` or an ending of the steward), or once
> it was not refreshed for `claim_lapse`. A landed hand-back alone SHALL
> free no change.
>
> #### Scenario: a landed branch drops its claim {#coding-loop/FR-611/S1}
> - **GIVEN** a claim on C by `lane/x` taken at mirror `main` commit M0 and last refreshed with `head` H1, a mirror `main` that now holds H1, and a lane report that ends in `x-DONE H1`
> - **WHEN** the watch ticks
> - **THEN** `refs/claims/C` is gone, one `claim_lapsed` event names C, `lane/x`, `merged` and H1, no inbox item is opened, and the start rule decides C as unclaimed
>
> #### Scenario: a landed hand-back keeps the claim of a lane that works on {#coding-loop/FR-611/S5}
> - **GIVEN** the claim of S1 five minutes old, and a report that ends in `x-READY H1`, or no report
> - **WHEN** the watch ticks, and ticks again once the claim was not refreshed for seven hours
> - **THEN** the first tick keeps the claim and starts nothing, and the second drops it as `merged` with no inbox item

## Behavior change?

**YES**

A running lane keeps its change. On a host without `lane_reports` a change
whose lane landed and ended is free after `claim_lapse` (6 h) or a
`release`, not at once.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [x] tests for `coding-loop/FR-611/S1`, `coding-loop/FR-611/S5`

## Alternatives considered

- A process working in the lane's checkout as the sign of life. Rejected as
  the only sign: a claim of the commit hook records no checkout, and the
  watch cannot read the working directory of another account's process.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: A landed part does not end a lane that still works.
