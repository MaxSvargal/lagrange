# SCR-002: this change's `testing/FR-295` block says the products are built before a push, and `run-the-product-canary-after-the-landing` moves the non-blocking ones to a host after it

Status: accepted

## Trigger

Signature: contradiction
Criterion: `testing/FR-295`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

This change's `testing/FR-295` block opens with "Before a push to main, the gate SHALL build each product named in the canary file", and its scenarios 1 to 4 speak of "the step" and "the push proceeds".

## Why the loop cannot satisfy it

`run-the-product-canary-after-the-landing` MODIFIES the same requirement: a blocking product still builds in `mix prepush` and fails the push, and every other product builds on dev1 after the landing and is reported in a verdict row. The two blocks replace each other whole at archive, so the later archive holds one reading and drops the other's clause. Tasks 4.1 and 4.2 of this change (every precommit step) are unaffected, since they change what `Ops.Canary` runs per product and not where.

## Fault layer

Spec

## Proposed replacement

Option A (recommended): leave this change's text and tasks as they stand, and archive it before the other lands, or let the other change's block (which keeps this change's steps, suites and blocking clauses) carry the requirement when it lands. No edit here; the SCR records the overlap so a person archives in that order or accepts the other's block.

Option B: rewrite this change's block to the other's text now. It would move the build site in a change whose tasks are about build steps, and tie two changes together.

## Behavior change?

**NO**

The steps, suites and blocking rule stay as this change defines them; only where the non-blocking ones run moves, in the other change.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] none of specs/testing/spec.md, contract.yaml, tasks.md or tests; the overlap is resolved at archive in favour of `run-the-product-canary-after-the-landing`'s block

## Alternatives considered

Option B above, rejected for coupling.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: Accepted as proposed, Option A. No edit to this change. The `testing/FR-295` block of `run-the-product-canary-after-the-landing` keeps this change's steps, suites and blocking clauses and moves the non-blocking builds to a host after the landing, so the later archive carries the requirement.
