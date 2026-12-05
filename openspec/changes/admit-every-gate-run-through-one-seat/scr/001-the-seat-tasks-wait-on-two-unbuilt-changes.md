# SCR-001: tasks 1.2 to 6.1 need two changes that have no task built

Status: accepted

Recommended: keep the order as written and hold tasks 1.2 to 6.1 until `declare-gatehouse-settings-in-one-schema` has built its resolved settings file and `give-every-repository-one-gate-ladder-and-lane-worker` the rung's `seat:` and `offload:` properties; task 1.1 is done on its own.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: blocked dependency
Criterion: `gates/FR-056` to `gates/FR-060`
Iterations affected: 1 (lane/lggq-1124, after task 1.1)
Cost to date on this criterion: $0.00

## Current text

> ## Depends on
>
> - `declare-gatehouse-settings-in-one-schema`: the door reads the resolved
>   settings file instead of evaluating `.gatehouse.exs`, and `seat:`
>   (capacity, default memory, starvation age, targets) is a schema section.
> - `give-every-repository-one-gate-ladder-and-lane-worker`: admission
>   reads the rung's `seat:` and `offload:` properties, never its name.

## Why the loop cannot satisfy it

MEASURED 2026-11-24 on `origin/main` 8712d72ee: `declare-gatehouse-settings-in-one-schema`
has 0 of 9 tasks ticked and `give-every-repository-one-gate-ladder-and-lane-worker`
0 of 19. No resolved settings file, no `seat:` section and no rung `seat:`
property exist.

- Task 1.2's scenarios reach past the seat: `gates/FR-056/S1` reads the
  dimension in `mix gatehouse.heavy status`, and `S2` and `S4` start
  `mix prepush`, which takes a seat only once the door of task 2.1 is in
  the rung's alias. A `Gatehouse.Seat` tested alone would pass S3 and S5
  and leave S1, S2 and S4 to a later task.
- Task 1.2 moves `GateSlot.Peak` into `Gatehouse.Seat.Peak`. `GateSlot` is
  loaded by `Code.require_file` before the deps compile (`./mix.exs:1-3`),
  so it cannot call a module of a compiled package until the door replaces
  it (task 2.1); the move needs the door first, or a copy kept until 2.1,
  which `gates/FR-057` and design D3 forbid for the arrival order.
- Task 2.1's door reads the resolved settings file (design D4,
  `gates/FR-058`), which does not exist; 3.1, 3.2, 4.1, 5.1 and 6.1 follow
  from 1.2 and 2.1.

## Fault layer

Plan

The tasks are ordered right within the change; the change's two
dependencies were approved but not built.

## Proposed replacement

No text change. The orchestrator schedules tasks 1.2 to 6.1 after the two
dependencies land, or a person approves building them first.

## Behavior change?

**NO**

## Blast radius

contained
Capabilities affected: gates

## Downstream regeneration required

- [ ] none

## Alternatives considered

- Build `Gatehouse.Seat` now with its capacity passed in, and leave S1, S2
  and S4 open. Rejected: task 1.2 would close with three of its five
  scenarios untested, and its `Peak` move cannot land while `GateSlot`
  loads before the compile.
- Let the door evaluate `.gatehouse.exs` until the schema lands. Rejected:
  `gates/FR-058` says the door SHALL NOT evaluate it, and the task's fault
  plan tests exactly that.

## Decision

By: orchestrator (on the owner's behalf, standing grant 13)
Date: 2026-12-03
Rationale: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: accepted as recommended; tasks 1.2 to 6.1 wait until `declare-gatehouse-settings-in-one-schema` and `give-every-repository-one-gate-ladder-and-lane-worker` land, no text change. Reason: both still have no task ticked on main 95d7d4b7d, and building the seat first would close task 1.2 with three of its five scenarios untested.
