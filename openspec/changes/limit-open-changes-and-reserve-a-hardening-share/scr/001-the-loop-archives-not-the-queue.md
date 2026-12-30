# SCR-001: the plan leaves archiving to a sweep that was withdrawn

Status: accepted

Recommended: accept; the plan then names only what lives.

## Trigger

Signature: approved text that cites a withdrawn requirement
Criterion: `coding-loop/FR-157`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

proposal.md:

> - Archiving. `land-every-lane-through-one-queue` archives on landing and
>   sweeps with `--archive-done` (`coding-loop/FR-157`). This change only
>   counts what that sweep leaves and files archive changes as hardening.

design.md:

> - `coding-loop/FR-157` (`land-every-lane-through-one-queue`): the archive
>   sweep. Not rebuilt; its changes are filed `lane_kind: hardening`.

## Why the loop cannot satisfy it

`openspec/changes/archive/2026-12-30-land-every-lane-through-one-queue/scr/002-the-queue-lands-in-order-and-does-nothing-else.md` withdrew
`coding-loop/FR-157` on 2026-12-30: it was never built, and later rules do its work. A
session that plans this change would look for it and find nothing.

## Fault layer

Plan. No requirement of this change is wrong.

## Proposed replacement

proposal.md:

> - Archiving. The loop archives a change that arrives finished
>   (`coding-loop/FR-269`). This change only counts what that leaves and
>   files archive changes as hardening.

design.md:

> - `coding-loop/FR-269`: the loop's archive of a change that arrives
>   finished. Not rebuilt; its changes are filed `lane_kind: hardening`.

## Behavior change?

**NO**. No requirement, scenario or task changes.

## Blast radius

isolated. Capabilities affected: none.

## Downstream regeneration required

- [x] proposal.md and design.md
- [x] specs, contract.yaml and tasks.md: none

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-30
Rationale: The operator asked for this repair in chat on 2026-12-30: "Yes, do all three and merge to main".
