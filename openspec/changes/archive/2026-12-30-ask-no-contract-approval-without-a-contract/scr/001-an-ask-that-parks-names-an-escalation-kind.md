# SCR-001: an ask that parks names an escalation kind

Status: accepted

Recommended: accept.

## Trigger

Signature: `contract_ask_refused_test.exs` S2 and S3 end `:converged` where they expect a parked run
Criterion: `coding-loop/FR-808/S2`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

> - **WHEN** the coder asks for its reapproval
> - **GIVEN** a contractless change and a coder ask "blocked: task 1.1 missing", whose note mentions the word contract only in passing

## Why the loop cannot satisfy it

Since `coding-loop/FR-10017` a free-text `blocked` goes back to its session to decide, and only a listed kind parks. Both scenarios still named a free-text ask.

## Fault layer

Specification text and the two tests' input. The check of `coding-loop/FR-808` is right.

## Proposed replacement

> - **WHEN** the coder asks for its reapproval in a `blocked` of an escalation kind
> - **GIVEN** a contractless change and a `blocked` of an escalation kind reading "task 1.1 missing", which mentions the word contract only in passing

## Behavior change?

**NO**. The runner already behaves this way; both tests keep every assertion and name the kind `product_question`.

## Blast radius

isolated. Capabilities affected: coding-loop (wording of S2 and S3).

## Downstream regeneration required

- [x] specs/coding-loop/spec.md
- [x] `packages/lagrange_loop/test/lagrange/loop/contract_ask_refused_test.exs`: the input of S2 and S3
- [x] contract.yaml: none

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-30
Rationale: The scenarios follow the later rule on which asks may park. No obligation of FR-808 changes.
