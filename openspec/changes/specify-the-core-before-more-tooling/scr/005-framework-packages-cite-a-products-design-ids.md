# SCR-005: framework packages cite 13 `design` ids of a product's spec

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: remove the citations: a framework package does not cite a product's spec.
Covers: ops/baselines/cited_ids.tsv#design

## Trigger

Signature: contradiction
Criterion: `ops/baselines/cited_ids.tsv` row `design`

## Current text

> `design/FR-007`, `FR-016`, `FR-018`, `FR-177`, `FR-194`, `FR-215`, `FR-269`, `FR-279`, `FR-292`, `FR-311`, `FR-336`, `FR-418` and `FR-446`, cited from `lagrange_storage`, `lagrange_site`, `lagrange_kernel`, `lagrange_browser`, `lagrange_web_kit`, `lagrange_gen` and `lagrange_payments`

## Why the loop cannot satisfy it

The `design` capability belongs to a product. A package names no product, and a product's spec ids are the same kind of name.

## Fault layer

Spec

## Proposed replacement

> Each citation is deleted, or replaced by the framework requirement that states the same behaviour when one exists; the `design` row falls to 0.

## Behavior change?

**NO**

Only moduledocs and comments change.

## Blast radius

contained
Capabilities affected: none in Lagrange

## Alternatives considered

- Adopt the ids here. Rejected: they describe a product's design studio, not framework behaviour.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; design D8 of pay-down-the-ratchet-rows already decides the design row the same way (a framework package does not cite a product's rule: each case states the framework rule as a Lagrange requirement or is cut with split-the-core-from-the-agent-studio), and its task 2.4 lowers the row, 15 on main.
Superseded-by: change pay-down-the-ratchet-rows (design D8; task 2.4)
