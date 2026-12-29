# SCR-001: the wait scenario counts 2 overdue where its own threshold gives 1

Status: accepted

Recommended: accept; S3 reads `1 item overdue`.

## Trigger

Signature: scenario arithmetic
Criterion: `monitoring-console/FR-002/S3`
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

"three open items addressed to the person, aged 2, 20 and 50 hours, and
two addressed to the orchestrator, aged 10 and 30 minutes ... the oldest
2.1 d, and 2 items overdue"

## Why the loop cannot satisfy it

The requirement marks an item overdue when it waits longer than the
configured threshold, 24 hours by default. Of the ages 2 h, 20 h, 50 h,
10 min and 30 min only 50 h is over 24 hours, so a page that follows the
requirement reads 1. Reading 2 would need a threshold under 20 hours,
which the scenario does not configure.

## Fault layer

Spec

## Proposed replacement

"... the oldest 2.1 d, and 1 item overdue"

## Behavior change?

**NO**

The requirement's threshold stays; only the scenario's count is corrected.

## Blast radius

contained
Capabilities affected: monitoring-console

## Downstream regeneration required

- [ ] specs/monitoring-console/spec.md, `FR-002/S3`
- [x] test for `monitoring-console/FR-002/S3` (`waiting_test.exs` asserts 1)

## Alternatives considered

- Configure a 12 hour threshold in the scenario's GIVEN: rejected, it
  tests a non-default setting where the default is the case that matters.

## Decision

Accepted; S3 reads `1 item overdue`.

By: person (orchestrator, standing permissions 12 and 13)
Date: 2026-11-19
Rationale: a behaviour-preserving correction: the scenario's count now matches its own threshold.
