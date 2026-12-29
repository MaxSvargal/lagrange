# SCR-001: only a unit with a log file has its reason in the alert

Status: accepted

Recommended: accept; the root collector reads the last warnings of each failed lagrange unit of the system.

## Trigger

Signature: spec-gap
Criterion: deployment/FR-1931
Iterations affected: 0

## Current text

> the root collector writes the last non-empty line of the log of each failed system unit it is given a log for as `lasterr-system.txt` and no other unit's.

## Why the loop cannot satisfy it

`lagrange-disk-keeper.service` writes the failing step to root's journal,
which the loop account may not read. Its alert named no reason, and nobody who
got it could find one.

## Fault layer

Spec

## Proposed replacement

Replace "and no other unit's" by:

> . For every other failed `lagrange-*` system unit, `lagrange-health-units --probe` SHALL write the last three lines at warning level or above of the unit's last run, or its last line when it wrote none, as `lastwarn-system.txt`, and the collector SHALL carry them into `lasterr-system.txt`. No account's right to read a journal SHALL change.
>
> #### Scenario: a failed root unit without a log file {#deployment/FR-1931/S3}
> - **GIVEN** a failed `lagrange-*` system unit whose last run wrote two warnings to the journal, one that wrote a plain line, and a failed unit that is not lagrange's
> - **WHEN** the probe and then the collector run
> - **THEN** `lasterr-system.txt` holds the warnings of the first and the line of the second, and nothing of the third

`deployment/FR-2637` (change `bound-the-health-pass-to-seconds`) lists what the probe writes: add `lastwarn`.

Contract entry: `deployment/FR-1931/S3` in `test/loop_host_health_test.exs` (`lagrange_host`).

## Behavior change?

**YES**

The alert of a failed root unit ends with why it failed.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] the requirement's text and scenario in the change's spec delta
- [x] the test, landed with lane lghand-1229
- [ ] contract.yaml, by the person's approval

## Alternatives considered

The loop account in the journal's group: rejected, it widens a right. The journal read in the pass itself: rejected, `deployment/FR-2637` keeps the pass off the journal.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: an alert without a reason cannot be acted on; the probe runs as root already and no account gains a right to the journal. Contained: the health collector (standing grant 12).
