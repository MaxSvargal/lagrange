# SCR-002: coding-loop/FR-1544 reads as every repair; the code covers landing repairs

Status: accepted

Recommended: accept; narrow FR-1544's text to the landing repairs, matching the code.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-1544`
Iterations affected: 1 (lane default-the-framework-rows-of-a-product-gate, task 3.4)
Cost to date on this criterion: $0.00

## Current text

> A repair turn whose commit changes no file SHALL count as a failed
> repair round, and the next round's ask SHALL name the empty commit.

## Why the loop cannot satisfy it

Task 3.4 implements the rule in the landing's repairs
(`Lagrange.Loop.Runner.fix/6`: merge conflict, landing gate, review). The
finish gate's repair turns (`finish_red/5`) keep their own rule, so the
text claims more than the code does.

## Fault layer

Spec

## Proposed replacement

> A landing repair turn (a repair of the landing's merge conflict, landing
> gate or review findings) whose commit changes no file SHALL count as a
> failed repair round, and the next round's ask SHALL name the empty
> commit. A repair of the finish gate keeps its own rule.

## Behavior change?

**NO**

The text now says what task 3.4's code does.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md (FR-1544 and its S1)
- [x] tasks.md (no change)
- [x] tests (no change: `empty_land_repair_test.exs` covers a landing repair)

## Decision

By: orchestrator
Date: 2026-12-03
Rationale: accepted by the orchestrator, standing grant item 1, 2026-12-03; the text is narrowed to match the code.
