# SCR-001: A second switch removes the copy a live loop still runs from

Status: accepted

Recommended: a) a switch keeps each copy that a live process holds.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-10319`
Iterations affected: RESHER loop 8872f2a9 on 2026-12-24, crashed on `Lagrange.Loop.CodeIndex` not available
Cost to date on this criterion: one crashed loop and one MCP server answering "module not available"

## Current text

> A runtime switch SHALL remove every copy, build root and partial copy of the
> checkout but the running one, and the new one when it succeeds, whether it
> succeeds or not.

## Why the loop cannot satisfy it

"The running one" is the copy of the watch that switches. A loop or an MCP server
started before the switch before that runs from an older copy. The second switch
removes it: a module not loaded yet is gone, and each `mix` the loop starts with
its inherited `LAGRANGE_PATH` fails. `coding-loop/FR-1948` says a run keeps the
code it started with.

## Fault layer

Spec

## Proposed replacement

a) "... but the running one, each one a live process of the loop holds, and the
   new one when it succeeds, ..." A loop, the watch, a delivery and the MCP server
   hold their copy at start, by a file `.git/live-PID` in it. New scenario S4: a
   watch switches beside an older copy a live process holds; the copy and its build
   root stay, and the first switch after the process ended removes them
   (`test/lagrange/loop/runtime_test.exs`).
b) Leave the text; loading every module at start covers the modules alone, not the
   processes a loop starts later.

## Behavior change?

**YES**

An older copy stays on disk while a process runs from it. Already in lane
lgturns-1224 by the owner's order of 2026-12-24.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tag the test in `runtime_test.exs` with `coding-loop/FR-10319/S4` (it keys the requirement until then)

## Alternatives considered

The owner a loop records in its row names a unit or a pid and not the copy it runs
from, and an MCP server records nothing.

## Decision

By: orchestrator, under grant 12 of 2026-11-13 (contained)
Date: 2026-12-24
Rationale: Option a). A run keeps the code it started with; the copies go when their last process ends.
