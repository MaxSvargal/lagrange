# SCR-001: Task 2.1 moves an access checklist that does not exist yet

Status: accepted

Recommended: order this change's task 2.1 after `check-access-in-every-review-and-task-record` lands, and keep 1.1, 2.2 and 3.1 here.

## Trigger

Signature: contradiction
Criterion: coding-loop/FR-2183 (task 2.1)
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> Then declare the review kind's `subjects/2` from the access subject listing of `coding-loop/FR-1630`, as class `access`. Remove the `checklist` schema property and its own missing-answer rule, and keep `checklist` in the `reviewed` event. Keep the `FR-1630` scenarios in `packages/lagrange_loop/test/lagrange/loop/` green, unchanged.

## Why the loop cannot satisfy it

`coding-loop/FR-1630` is held only by the open change `check-access-in-every-review-and-task-record`, whose tasks are all unticked. No `Lagrange.Loop.AccessSubjects` listing exists in `packages/lagrange_loop/lib/`, no `FR-1630` scenario exists in `packages/lagrange_loop/test/`, and the `checklist` property the review schema holds today belongs to the design checklist of `Lagrange.Loop.DesignChecklist`, not to access. The task's inputs (the access listing, its missing-answer rule, its scenarios) are missing, so 2.1 would have to build FR-1630 first, which is another change's scope and contract.

## Fault layer

Plan

The task order assumes FR-1630 landed before this change; it has not.

## Proposed replacement

> 2.1 depends on `check-access-in-every-review-and-task-record` (all its tasks ticked). Until then the task waits; the shared subject check of `coding-loop/FR-2182` lands without it.

## Behavior change?

**NO**

Only the order of tasks changes; FR-2183 reads the same once FR-1630 exists.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [x] tasks.md (regenerate, do not hand-patch)
- [ ] tests for coding-loop/FR-2183

## Alternatives considered

Build FR-1630 inside this task: rejected, it is another approved change's scope, with its own contract and scenarios. Move the design checklist into an `access` class: rejected, the design checklist is not the access listing FR-2183 names, and the class would carry wrong subjects.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: Only the order of tasks changes; FR-2183 reads the same once FR-1630 exists. Contained, no behaviour change (standing permission 1).
