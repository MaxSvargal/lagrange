# SCR-003: `coding-loop/FR-10012` alerts for a branch nobody handed back

Status: accepted

Recommended: accept the replacement: only a branch whose lane report hands it back alerts.

## Trigger

Signature: false alert
Criterion: `coding-loop/FR-10012/S2`
Iterations affected: 0 (found on the loop host, item 66f31473)
Cost to date on this criterion: $0.00

## Current text

> At each tick the watch SHALL keep one open `handback:BRANCH` alert item,
> for the orchestrator, for each hand-back older than 30 minutes

## Why the loop cannot satisfy it

`coding-loop/FR-10011` calls every unlanded `lane/*` branch a hand-back.
`lane/rs250-base` keeps the work of a stopped run as the base of
`lane/rs250a-1229`; it has no report and no `READY` line, and the item told
the orchestrator to land it, which would land a known conflict.

## Fault layer

Spec

## Proposed replacement

> On a host whose profile names `lane_reports`, the watch SHALL count a
> branch `lane/NAME` for the alert only when `NAME.report` there holds a
> `NAME-READY` or `NAME-DONE` line. The status line and the refusal of
> `coding-loop/FR-10011` SHALL still name every unlanded branch.
>
> #### Scenario: a branch without a hand-back in its lane's report alerts nobody {#coding-loop/FR-10012/S3}
> - **GIVEN** `lane/base-1` and `lane/fix-1`, both unlanded for 45 minutes, and a report of `fix-1` with a `READY` line
> - **WHEN** the watch's hand-back step runs
> - **THEN** one item stands, for `lane/fix-1`

## Behavior change?

**YES**

Fewer false alerts. A host without `lane_reports` alerts as before.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [x] test for `coding-loop/FR-10012/S3`

## Alternatives considered

- Leave out a branch that a later lane branch contains. Rejected: a lane
  pushes at its end only, so the base alerts for as long as the lane runs.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: A base branch that nobody handed back is not work to land.
