# SCR-001: task 4.1 asks for runs in two product checkouts this host does not hold

Status: proposed

Recommended: accept; narrow 4.1's oracle to Lagrange and the in-repo fixture products.

Owner instruction in the lane brief (2026-12-19) names this narrowing; the decision is left to the person or the orchestrator.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `read-a-products-openspec-dialect` task 4.1
Iterations affected: 1 (lane/lgdialect-1219)
Cost to date on this criterion: $0.00

## Current text

> Run `mix precommit` in Lagrange, axonn and Reelsberry, and `openspec validate read-a-products-openspec-dialect --strict`; oracle: neither product's gate output changes except for an empty-input `warned`.

## Why the loop cannot satisfy it

The axonn and Reelsberry checkouts belong to another project and are not on this host; the owner ruled on 2026-12-19 that they are not fetched or run from a Lagrange lane. Task 4.1 has waited on them since 2026-11-05.

## Fault layer

Task

The change's code is done and its six other tasks are ticked; only the verification scope names checkouts a Lagrange lane cannot reach.

## Proposed replacement

> Run `mix precommit` in Lagrange, and `openspec validate read-a-products-openspec-dialect --strict`; oracle: the in-repo fixture products' gate output does not change except for an empty-input `warned`.

## Behavior change?

**NO**

The change's code and specs are untouched; only where its last check runs is narrowed. A product's own run stays that product's to make after it pins this version.

## Blast radius

contained
Capabilities affected: none

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/<capability>/spec.md
- [ ] tasks.md (4.1 text only)
- [ ] tests for none

## Alternatives considered

Leave 4.1 open until a product checkout is pinned to this branch: rejected, it holds the archive and RESHER 151 7.6 for a run Lagrange cannot make.

## Decision

By:
Date:
Rationale:
