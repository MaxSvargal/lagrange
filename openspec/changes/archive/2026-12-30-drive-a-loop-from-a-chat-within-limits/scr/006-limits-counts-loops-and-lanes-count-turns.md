# SCR-006: `coding-loop/FR-012` gives `limits` the turns at once, and main limits loops there and turns by `lanes:`

Status: accepted

Covers: contract.yaml#coding-loop/FR-012/S1
Covers: contract.yaml#coding-loop/FR-012/S3

Recommended: accept; `limits --turns` limits the loops the watch starts, `lanes:` the coder turns, and neither cuts a turn short.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-012`, `coding-loop/FR-012/S1`, `S3` (task 2.3)
Iterations affected: none; found while closing the change on 2026-12-30

## Current text

> `mix lagrange.loop limits` SHALL show and set the most coder turns that
> run at once on the machine. [...] An unset limit SHALL show as none, not
> as a number.

## Why the loop cannot satisfy it

`Lagrange.Loop.Limits` counts loops: the watch starts a loop only while
fewer than `limits --turns N` run, and an unset limit is a default read
from cores and memory and shown as a number, by the archived
`coding-loop/FR-321`. Coder turns are counted apart, by
`Lagrange.Loop.TurnSlots` under the `lanes:` of the host profile or of
each account (`coding-loop/FR-140`): a turn starts only when a slot is
free and holds it to its end, so a lower limit cuts none short. Two more
open changes restate `coding-loop/FR-012` with the sentence this one asks
to change: `stabilize-the-loop-and-main-gate` and
`deliver-a-decided-answer-to-its-run`; they need the same edit.

## Fault layer

Spec

## Proposed replacement

> `mix lagrange.loop limits` SHALL show and set the most loops the watch
> runs at once on the machine; an unset limit SHALL show the default of
> `coding-loop/FR-321`, marked as a default. The loop SHALL start a coder
> turn only when the `lanes:` of its host or account leave room
> (`coding-loop/FR-140`), and otherwise wait, marked in `status` with what
> holds it. Neither limit SHALL cut short a turn in progress.

S1 and S3 say "`lanes:` set to" for "the limit of turns at once set to".

## Behavior change?

**NO**

## Blast radius

contained
Capabilities affected: coding-loop, loop-resources

## Downstream regeneration required

- [x] contract.yaml (test path of S1 and S3)
- [x] tasks.md (task 2.3)
- [x] the same requirement in the two changes named above

## Alternatives considered

- Make `limits --turns` limit turns and add a flag for loops. Rejected: the
  hosts' settings and `coding-loop/FR-321` use it for loops today.

## Decision

By: orchestrator
Date: 2026-12-30
Rationale: Accepted under grants 1 and 13: loops and turns are counted apart on main, and neither limit cuts a turn short.
