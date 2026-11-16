# SCR-001: `coding-loop/FR-233` holds a change by its own `priority:` alone, so the blocker of a prioritized change waits under the hold

Status: accepted

Recommended: accept the proposed text: the hold reads the priority of `coding-loop/FR-492`, own or inherited from a change that waits on it; behaviour YES.

Covers: openspec/changes/keep-the-inbox-to-decisions/specs/coding-loop/spec.md#coding-loop/FR-233

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-233`
Iterations affected: 0 (found while implementing `wait-less-on-dependency-chains`, before task 4.1)
Cost to date on this criterion: $0.00

## Current text

> While the hold is active, the watch SHALL NOT start a code loop or a plan run for a change whose metadata sets no `priority:`, SHALL list each such startable change as waiting in `status` (`coding-loop/FR-421`) ...

## Why the loop cannot satisfy it

`wait-less-on-dependency-chains` (approved) adds `coding-loop/FR-492`: a
change's priority is the lowest of its own `priority:` and that of every
open change waiting on it, and "the start order and the hold of
`coding-loop/FR-233` SHALL read that priority". `coding-loop/FR-233` reads
"whose metadata sets no `priority:`". Under the hold, change B with
`priority: 1` that waits on A with no `priority:` would never start: A is
held for having no priority of its own, and B waits on A. The two texts
decide A differently, and `coding-loop/FR-492/S3` asserts the reading this
SCR proposes.

## Fault layer

Spec

The hold was written before priority could be inherited.

## Proposed replacement

> Replace "for a change whose metadata sets no `priority:`" with "for a change that has no priority as `coding-loop/FR-492` reads it (its own `priority:`, or one inherited from an open change that waits on it)", and in the reason `status` prints for a change it starts under the hold on an inherited priority, name the change the priority came from. Scenarios S1 to S3 stay as written: none of their changes inherits a priority.

## Behavior change?

**YES**

Under the hold, the watch starts a change with no `priority:` of its own when
a prioritized change waits on it, where today it holds it.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] contract.yaml (no change: the scenarios stay)
- [x] specs/coding-loop/spec.md
- [x] tasks.md (no change: the new behaviour is built by wait-less-on-dependency-chains)
- [x] tests for `coding-loop/FR-233/S1` (the inherited case is guarded by `coding-loop/FR-492/S3` in `wait-less-on-dependency-chains`)

## Alternatives considered

Leave the hold on own `priority:` and ask the orchestrator to set a priority
on each blocker by hand. Rejected: the orchestrator would have to walk every
chain on each tick, which is the work `coding-loop/FR-492` takes off it, and a
missed blocker deadlocks the prioritized change silently.

## Decision

By: orchestrator, under the owner's standing permission 13
Date: 2026-11-16
Rationale: wait-less-on-dependency-chains is approved and its met rule and priority order hold for the whole loop; one reading of the base for the roadmap and the watch.
