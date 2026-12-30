# SCR-001: `coding-loop/FR-1507` names one landing and `coding-loop/FR-403` one change, and the code now holds more

Status: accepted

Recommended: accept both replacements; the code and its tests are on `lane/lgpush-1230`.

## Trigger

Signature: missing requirement
Criterion: `coding-loop/FR-1507/S2`, `coding-loop/FR-403`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

`coding-loop/FR-1507`:

> A finish-gate park and a landing that merged with `pushed=false` SHALL each open an inbox item
> for the orchestrator, not for the person.

`coding-loop/FR-403` lets the lane start command claim the change `--change` names, and
`coding-loop/FR-391` the changes `claim --branch NAME CHANGE...` lists.

## Why it falls short

A task landing opened no item, no item named the setting that kept the landings local, and none
closed by itself. A lane whose name holds no change number, or that works on several changes,
started with no claim, so the loop could take the same change.

## Fault layer

Spec

## Proposed replacement

Added to `coding-loop/FR-1507`:

> While a repository's landings of the last day after its last pushed one record `pushed=false`,
> it SHALL have one open item naming the newest merge, their count and the setting or remote that
> keeps them local; each health pass SHALL sync it, and it SHALL close once a later landing is
> pushed or the mirror holds the newest merge.

Added to `coding-loop/FR-403`:

> A row of the host profile's `lane_queue` MAY name its lane's changes in a word
> `changes=ID,ID`, a number standing for the one change folder that starts with it. The lane start
> command, and `mix lagrange.loop claim --branch NAME` without a change, SHALL claim each of them
> for the lane before it starts; the lane start command SHALL keep no claim when one is refused.

## Behavior change?

**YES**

The item stays until the mirror has the landings, and a claim for each change of a queued lane.

## Decision

By: orchestrator (standing permissions item 12, contained)
Date: 2026-12-30
Rationale: both additions only show and claim more: one item instead of none for a landing that stays local, and a claim for each change a queued lane names. Each has a test and a fault.
