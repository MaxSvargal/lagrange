# SCR-001: a pass queries the database for each closed ask

Status: accepted

Recommended: accept the addition: `coding-loop/FR-1653` bounds what a pass reads for an ask that is not open.

## Trigger

Signature: omission
Criterion: `coding-loop/FR-1653/S2`
Iterations affected: 0 (found on the loop host, 2026-12-28)
Cost to date on this criterion: $0.00

## Current text

> A rule entry SHALL answer one run at most

## Why the loop cannot satisfy it

The text says what a rule answers, not what a pass may read. The pass asked for
the hold and the caps of every ask of the stream before it looked whether the
ask was open. On the loop host the stream holds 6302 asks, 49 of them open, and
5 rule entries per repository: about 31500 candidates, each with a query and a
`git rev-parse`. One pass ran over 16 minutes against a period of 5.

## Fault layer

Spec

The cost of a pass is not bounded by the open asks.

## Proposed replacement

Add to `coding-loop/FR-1653`:

> A live pass SHALL read no hold, cap or other row of the database for an ask
> that is not open.

Add the scenario:

> #### Scenario: closed asks cost a pass no database read {#coding-loop/FR-1653/S3}
> - **GIVEN** a live rule entry and a stream of twelve asks, each closed
> - **WHEN** a steward pass runs
> - **THEN** it sends the database as many queries as a pass over an empty stream

## Behavior change?

**YES**

The rules answer the same asks. A pass costs what its open asks cost.

## Blast radius

isolated
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)

## Alternatives considered

- A longer period of the timer. Rejected: the stream grows, so the pass does too.
- Keep the answers of the queries over a pass. Rejected: a closed ask needs none.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: The cost of a pass follows the open asks, not the whole stream.
