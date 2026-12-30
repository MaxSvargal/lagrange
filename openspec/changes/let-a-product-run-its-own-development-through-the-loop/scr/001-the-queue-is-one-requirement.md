# SCR-001: the design cites a range of requirements of which one lives

Status: accepted

Recommended: accept; the plan then names only what lives.

## Trigger

Signature: approved text that cites a withdrawn requirement
Criterion: `coding-loop/FR-157`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

design.md:

> - `land-every-lane-through-one-queue` (`coding-loop/FR-155` to `FR-157`)

## Why the loop cannot satisfy it

`openspec/changes/archive/2026-12-30-land-every-lane-through-one-queue/scr/002-the-queue-lands-in-order-and-does-nothing-else.md` withdrew
`coding-loop/FR-157` on 2026-12-30: it was never built, and later rules do its work. A
session that plans this change would look for it and find nothing.

## Fault layer

Plan. No requirement of this change is wrong.

## Proposed replacement

design.md:

> - `land-every-lane-through-one-queue` (`coding-loop/FR-155`)

## Behavior change?

**NO**. No requirement, scenario or task changes.

## Blast radius

isolated. Capabilities affected: none.

## Downstream regeneration required

- [x] design.md
- [x] specs, contract.yaml and tasks.md: none

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-30
Rationale: The operator asked for this repair in chat on 2026-12-30: "Yes, do all three and merge to main".
