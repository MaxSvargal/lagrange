# SCR-007: coding-loop/FR-293/S3 runs in a simulation world that no change has built yet

Status: accepted
Covers: openspec/changes/keep-one-live-loop-per-change/tasks.md#2.2

Recommended: accept option A; S3 runs two watch ticks at once over the store directly, in `live_loop_test.exs`, and the `duplicate_tick` fault kind of design D9 moves to `simulate-the-loop-with-a-fake-agent`, which builds the world.

<!-- Written by the agent that detected the problem (lane livefix4-1126, task 2.2). -->

## Trigger

Signature: dependency
Criterion: `coding-loop/FR-293/S3`, design D9, task 2.2
Iterations affected: 1 (lane/livefix4-1126, task 2.2)
Cost to date on this criterion: $0.00

## Current text

`coding-loop/FR-293/S3`:

> - **GIVEN** the simulation world of `coding-loop/FR-307` with change C startable, and two watch ticks run at once
> - **WHEN** both ticks finish
> - **THEN** C has one live loop, one `start_refused` event names C, and neither tick crashed

design.md D9:

> `Lagrange.Loop.Test.World.schedule/2` (`coding-loop/FR-307`) gets the
> `duplicate_tick` kind: at a scheduled tick, two ticks run at once.

## Why the loop cannot satisfy it

`Lagrange.Loop.Test.World` does not exist on main or on this branch: no file
under `packages/lagrange_loop` defines it. It is task 1.1 of
`simulate-the-loop-with-a-fake-agent` (move `world/3` out of
`packages/lagrange_loop/test/lagrange/loop/topology_test.exs`), and
`World.schedule/2` with its fault kinds is that change's task 4.1. None of
its tasks is ticked. Task 2.2 here can build the refusal handling of D3 and
the one-delivery-per-loop rule, and S7, but not S3 as written, so it cannot
be ticked until that change lands its 1.1 to 4.1.

## Fault layer

Spec

## Proposed replacement

Option A (recommended): S3's GIVEN becomes

> - **GIVEN** change C startable, and two watch ticks of one repository run at once

and its WHEN and THEN keep their text. The test runs two `Watch.tick/2`
calls in two tasks on the shared sandbox connection, with a start stub that
records each launch, as `coding-loop/FR-293/S2` runs its two starts. Design
D9 is dropped from this change; `simulate-the-loop-with-a-fake-agent` adds
the `duplicate_tick` kind with its own scenario when it builds
`World.schedule/2`. Task 2.2 names `live_loop_test.exs` for S3.

Option B: keep S3 and D9, and leave task 2.2 open until
`simulate-the-loop-with-a-fake-agent` has landed its tasks 1.1 to 4.1. The
code of D3 and S7 waits on the branch with 2.2 unticked.

## Behavior change?

**NO**

The refusal handling is the same under both options. Only where S3's test
runs changes.

## Blast radius

local
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml: the test of `coding-loop/FR-293/S3` becomes `test/lagrange/loop/live_loop_test.exs`
- [ ] specs/coding-loop/spec.md (`coding-loop/FR-293/S3`, its GIVEN)
- [ ] design.md (D9 dropped, its Reuse record line)
- [ ] tasks.md (2.2: S3 in `live_loop_test.exs`, no `duplicate_tick`)

## Alternatives considered

- Build the world here. Rejected: it is the whole of another change's first
  four tasks, with its own design.
- Option B. Not recommended: by the user rule, a person running two watches
  of one checkout should get the refusal now; the guard needs no world, and
  the world will run the same tick when it lands.

## Decision

By: person
Date: 2026-11-25
Rationale: option A, as recommended, decided by the orchestrator under the owner's standing order of 2026-11-25 ("accept the recommended"). S3 runs two watch ticks at once in `live_loop_test.exs`; the `duplicate_tick` fault kind goes to `simulate-the-loop-with-a-fake-agent` with the world it builds.
