# SCR-003: proposal.md and design.md cite a line of the billing helper that task 1.1 removes

Status: accepted

Recommended: a person commit changes the citation `packages/lagrange_billing/test/test_helper.exs:8` in `proposal.md` and `design.md` to `packages/lagrange_billing/test/test_helper.exs:1` (the helper is now one `start_platform/1` call), or removes the line number.

## Trigger

Signature: environment
Criterion: testing/FR-1636 (billing's helper holds one `start_platform/1` call)
Iterations affected: 1
Cost to date on this criterion: 0

## Current text

> `packages/lagrange_billing/test/test_helper.exs:8`

## Why the loop cannot satisfy it

The task reduces the helper to one line, so `mix openspec.check` reports the citation as pointing past the end of the file. The lane may not edit approved proposal or design text.

## Fault layer

Task

## Proposed replacement

Cite the helper at line 1.

## Behavior change?

**NO**

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

none

## Decision

By: person (standing permission 13, orchestrator for Lagrange dev2)
Date: 2026-12-01
Rationale: accepted as recommended; the citation now names line 1 of the reduced helper in `proposal.md` and `design.md`. Reviewed with it: `derived_examples_test.exs` of billing held only the examples' product module, no test, and moved unchanged to `test/support/derived_examples_product.ex`, so no hand-written test was deleted (`testing/FR-1636`).
