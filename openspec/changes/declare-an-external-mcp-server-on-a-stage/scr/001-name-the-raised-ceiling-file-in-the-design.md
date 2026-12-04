# SCR-001: name the raised ceiling file in the design

Status: accepted

Recommended: accept; the design names the file whose raise task 2.2 made, with no change to any task.

<!-- Written by the integration's openspec.check fix on 2026-12-03. -->

## Trigger

Signature: missing citation
Criterion: the `raise decided` step of `mix openspec.check`
(`verification/FR-1093`): `ops/baselines/role_options.ceiling` names this
change in its `# change:` tail, and design.md names neither the file nor its key
Iterations affected: none; the tasks are done and unchanged
Cost to date on this criterion: $0.00

## Current text

design.md, Enforcement:

> The ceiling test enforces the count (`engine/FR-472`).

## Why the loop cannot satisfy it

Task 2.2 raised the ceiling by one, as the design decided, but the design
says "the ceiling test" without the file the raise lands in, so the check
cannot tie the raised row to the decision.

## Fault layer

Design

## Proposed replacement

> The ceiling test enforces the count (`engine/FR-472`),
> read from `ops/baselines/role_options.ceiling`, which this change raises from 13 to 14.

## Behavior change?

**NO**

Only design text changes.

## Blast radius

contained
Capabilities affected: none

## Downstream regeneration required

- [x] design.md: the Enforcement paragraph

## Alternatives considered

- Drop the `# change:` tail. Rejected: `bookkeeping.raises` then blocks the raised row.

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-03
Rationale: the design already decided the raise; the text now names its file.
