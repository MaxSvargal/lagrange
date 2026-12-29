# SCR-002: the delta drops a scenario title the living spec holds

Recommended: accept; keep the title "the second halt asks" with `repairs: 1`, and the case of `repairs: 2` in the same scenario; behaviour NO.

Status: accepted

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-377/S2`

## Current text

> #### Scenario: the continues are used up

## Why the loop cannot satisfy it

`openspec validate --strict` fails: it modifies the same requirement after `continue-a-halted-task-while-its-tree-advances` and must hold the same scenario.

## Fault layer

Spec

## Proposed replacement

The scenario "the second halt asks" with `repairs: 1`, which names the rule at its smallest bound, and the former case of `repairs: 2` in its THEN line.

## Behavior change?

**NO**

## Blast radius

contained
Capabilities affected: coding-loop

## Decision

By: orchestrator as the person (standing grant 1)
Date: 2026-12-29
Rationale: The rule and the code are unchanged; `overflow_continue_test.exs` checks both bounds.
