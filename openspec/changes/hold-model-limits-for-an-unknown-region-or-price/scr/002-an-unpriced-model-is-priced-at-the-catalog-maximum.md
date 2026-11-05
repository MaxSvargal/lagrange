# SCR-002: design D2 prices an unpriced model at the catalog maximum

Recommended: keep the maximum, with the new warning: an estimate that is too high never under-counts a budget.

Status: decided
Decision: D2 confirmed (owner, 2026-11-05); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: design.md, decision D2

## Current text

> Without it, the call is priced at the highest input and output prices in the catalog and marked `cost_estimated: true` on the emitted turn.

## Why the loop cannot satisfy it

The price is a budget decision with a cost either way, so the person confirms it.

## Fault layer

Plan

## Proposed replacement

> D2 stands; `name-an-estimated-model-price` names the estimate in the warning.

## Behavior change?

**NO**

This is what the code does.

## Blast radius

contained
Capabilities affected: model-access

## Alternatives considered

- Price an unpriced model at zero. Rejected: a budget that never trips is an unbounded charge.
- Price it at the catalog median. Rejected: it under-counts any model dearer than the median.

## Decision

Decided 2026-11-05: D2 confirmed (owner, 2026-11-05). An unpriced model
is priced at the catalog maximum, the turn is marked
`cost_estimated: true`, and `OPENAI_COMPATIBLE_USD_PER_MTOK` overrides
the estimate. Recorded in `design.md` D2; no spec, contract or task
changes.
