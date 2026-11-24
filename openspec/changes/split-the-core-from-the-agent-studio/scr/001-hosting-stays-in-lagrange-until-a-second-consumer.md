# SCR-001: design D7 leaves the home of `lagrange_hosting` to a decision on 2027-02-05

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: keep `lagrange_hosting` in Lagrange until a second consumer needs it elsewhere.
Due: 2027-02-05

## Trigger

Signature: contradiction
Criterion: design.md, decision D7; the `ops/moved.tsv` row `review 2027-02-05`

## Current text

> It stays in Lagrange until a decision point: on 2027-02-05, or when Reelsberry decides on sandboxes, whichever comes first.

## Why the loop cannot satisfy it

The decision point is the person's; four open changes edit the package and stay valid only while it stays.

## Fault layer

Plan

## Proposed replacement

> The package stays; the `review` row moves to the date a second consumer is named, or is dropped.

## Behavior change?

**NO**

Nothing moves.

## Blast radius

coupled
Capabilities affected: hosting, deployment

## Alternatives considered

- Move it into the product's repository on the date. Rejected: four open changes would be re-filed for a move no consumer asked for.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; ops/moved.tsv is not written yet (task 1.2 open) and the owner decided on 2026-11-05 to develop hosting in Lagrange, so D7, the proposal and task 1.2 drop the 2027-02-05 decision point and the review row: the package stays until a second consumer is named.
