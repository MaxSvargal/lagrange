# SCR-001: A ceiling halt at the seat's share is not the tree's red

Status: proposed

Recommended: retire the ceiling clause of `coding-loop/FR-1590` and its scenario `coding-loop/FR-1590/S4`; `coding-loop/FR-10398/S4` of this change states the rule.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-1590`, `coding-loop/FR-1590/S4`
Iterations affected: task 2.1 of this change
Cost to date on this criterion: not measured

## Current text

> A run with a failure that is neither a timeout nor a checkout error, or any VM-ceiling halt (status 137 with the ceiling line), SHALL keep its `real` class.

> #### Scenario: a ceiling halt is never harness {#coding-loop/FR-1590/S4}

## Why the loop cannot satisfy it

The orchestrator's task for lane lgverdict-1219 (2026-12-19, from the systemic review `~/manual/review-1219/gates.md`, D3 and D4): "VM ceiling from the seat share, not host RAM; exit 137 at the ceiling is harness". The ceiling came from the host's RAM, so the same tree passed on one host and was a "real" red, with a culprit search, on a smaller seat. `openspec validate --strict` refuses a MODIFIED block that drops or renames a scenario by name, so this change cannot rewrite S4 in place.

## Fault layer

Spec

## Proposed replacement

a) On archive, drop "or any VM-ceiling halt (status 137 with the ceiling line)" from `coding-loop/FR-1590` and remove `coding-loop/FR-1590/S4`; `coding-loop/FR-10398/S4` holds the rule.

Until then the one test of the ceiling halt, in `packages/lagrange_loop/test/lagrange/loop/harness_class_test.exs`, carries the tag of `coding-loop/FR-1590/S4` and the name of `coding-loop/FR-10398/S4`, and asserts the replacement.
