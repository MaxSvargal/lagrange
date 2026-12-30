# SCR-003: the plan names an archive step the queue does not have

Status: accepted

Recommended: accept; the plan then names only what lives.

## Trigger

Signature: approved text that cites a withdrawn requirement
Criterion: `coding-loop/FR-157`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

proposal.md:

> - `land-every-lane-through-one-queue` (`coding-loop/FR-157`,
>   `land --archive-done`): archiving a finished change as it lands through
>   the queue. The archive run lands through that queue when it exists, and
>   through `coding-loop/FR-032` until then.

## Why the loop cannot satisfy it

`openspec/changes/archive/2026-12-30-land-every-lane-through-one-queue/scr/002-the-queue-lands-in-order-and-does-nothing-else.md` withdrew
`coding-loop/FR-157` on 2026-12-30: it was never built, and later rules do its work. A
session that plans this change would look for it and find nothing.

## Fault layer

Plan. No requirement of this change is wrong.

## Proposed replacement

proposal.md:

> - `land-every-lane-through-one-queue` (`coding-loop/FR-155`): the landing
>   queue. It lands branches and archives nothing; the loop archives a change
>   that arrives finished (`coding-loop/FR-269`). The archive run lands
>   through that queue.

## Behavior change?

**NO**. No requirement, scenario or task changes.

## Blast radius

isolated. Capabilities affected: none.

## Downstream regeneration required

- [x] proposal.md
- [x] specs, contract.yaml and tasks.md: none

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-30
Rationale: The operator asked for this repair in chat on 2026-12-30: "Yes, do all three and merge to main".
