# SCR-006: the own reach p50 gates the default, and it measures cost, not soundness

Status: accepted

Recommended: accept; the node mode becomes the default when the reference diff's selection meets its target and the replay of task 4.1 misses no failing test, and the own reach p50 is recorded with no target.

<!-- Written by the agent that detected the problem, on the owner's direction. -->

## Trigger

Signature: target unreachable as written
Criterion: proposal.md "Targets" and design.md Decision 8 (the own reach p50 under 150 files), against task 5.2 (the default)
Iterations affected: 1 (lane `select-by-reach`, 2026-11-17)
Cost to date on this criterion: $0.00

## Current text

proposal.md, "Targets":

> - the p50 of a test's own reach, without its app's helper and without
>   the globals, is under 150 files.

design.md Decision 8, the acceptance check of task 5.1, and tasks.md:

> - [ ] 5.1 ... Done when the node selection is under 200 tests and the p50 of the own reach is under 150 files (Decision 8).
> - [ ] 5.2 Make `node` the default after 4.1 and 5.1 pass ...

## Why the loop cannot satisfy it

On `baf90dae` (MEASURED 2026-11-17, developer Mac) the own reach p50 is
311 files, and 251 with `use Boundary` not driving its module (SCR-005).
The selection for `aaee19ef` to `baf90dae` is 296, and 175 with SCR-005,
under its target of 200. The rest of the own reach is real reach: a test
that calls one function of a wide module reaches what that function
calls, and narrowing it further means narrowing the globals
(`testing/FR-1097`) and what a helper boots, both non-goals here.

The own reach p50 says how wide a key is, which is a cost: a wider key
re-runs a test more often. It says nothing about whether a selection
misses a failing test; that is what the replay of task 4.1 measures. A
cost figure that blocks the default keeps every prepush on the module
selection, which selects every test of the reference diff (1612 of
1612).

## Fault layer

Plan

The proposal and design gate the default on two figures, one of which
measures cost and not safety. The requirements (`testing/FR-1296` to
`testing/FR-1298`) name no figure and are unchanged.

## Proposed replacement

proposal.md, "Targets": one acceptance target, the selection; the own
reach p50 becomes a recorded figure with no target, like the full
closure's.

design.md Decision 8: the acceptance check of task 5.2 is

- `aaee19ef` to `baf90dae` selects under 200 tests under the node mode
  (175 with SCR-005);
- the replay of task 4.1 reports no miss: no test file that fails under
  a fault is outside the node selection while the module-level closure
  selects it;
- recorded, with no target: the own reach p10, p50, p90 and max, and
  the full closure's, with and without the globals.

The safety net after the switch is the full run on `main` with the
module mode (`mix test.lanes --full`, `testing/FR-1298`'s closure-miss
line, and task 6.2).

tasks.md: task 5.1 is done when the node selection is under 200 tests,
with the own reach recorded; task 5.2 makes `node` the default when 4.1
reports no miss and 5.1 is done.

contract.yaml: no change; no scenario is added or removed.

## Behavior change?

**NO**

The code is unchanged. The default flips sooner: when 4.1 and 5.1 pass,
without the own reach under 150.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] proposal.md ("Targets")
- [x] design.md (Decision 8, the acceptance check)
- [x] tasks.md (tasks 5.1 and 5.2)

## Alternatives considered

- Keep the own reach target and narrow the reach further first:
  rejected, the remaining width is real reach, and narrowing the
  globals and the helpers' boot are separate changes.
- Relax the own reach target to a higher number: rejected, any number
  gates the default on cost; the replay is the safety gate.
- Flip the default with no replay: rejected, the replay is the only
  check that a selection misses no failing test.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: The default is gated on what keeps a failing test from being missed, the selection target and a replay with no miss, while the own reach p50 is a cost figure recorded each time and the full module run on `main` stays the safety net.
