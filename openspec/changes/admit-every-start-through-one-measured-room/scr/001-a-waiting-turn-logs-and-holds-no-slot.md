# SCR-001: A turn waiting in load admission logs its reason and holds no slot

Status: accepted

Recommended: a) extend `coding-loop/FR-9333` with the text and scenarios S2 to S4 below.

## Trigger

Signature: gap
Criterion: `coding-loop/FR-9333`
Iterations affected: lane lgadmit-1220 (2026-12-20), written after the change was approved on main
Cost to date on this criterion: ten RESHER runners on 178 waited about 2 h each in `Lagrange.Loop.Accounts.load_wait/3` on 2026-12-20, read as hung (crash dump `~/manual/crash-24415f69-1220.dump`, hold reason "waiting: io pressure 40.46 at or over 10.0 (full avg60)")

## Current text

> Beside the swap check of `coding-loop/FR-1922`, `Lagrange.Loop.Room.check/1`
> SHALL ask `Gatehouse.HeavyRun.Room` for a `turn` ranked as product work and
> wait while it answers a reason, the reason in the turn's hold.

## Why the loop cannot satisfy it

The text says nothing about IO pressure for a turn, about what the operator
sees while a turn waits, or about the turn slot. `testing/FR-9330` on main
already exempts a turn from IO pressure; `coding-loop/FR-884` records a
`turn_waiting` event only each 30 minutes, so a runner log stays silent for
up to half an hour and the runner reads as hung.

## Fault layer

Spec

## Proposed replacement

a) Append to `coding-loop/FR-9333`: "A turn, an agent session, SHALL NOT be
   held by IO pressure, which holds only the starts that write the disk
   (`testing/FR-9330`). While it waits, the turn SHALL log a runner line
   with the reason, its reading and bound, when the wait starts and each 5
   minutes, and SHALL hold no machine or account turn slot." Add to
   `contract.yaml`:
   - S2 IO pressure over the gate bound lets a turn in: no swap growth and
     IO pressure `full avg60` 40.46; a turn starts, a gate run on the same
     reading is held naming 40.46
     (`test/lagrange/loop/room_host_test.exs`).
   - S3 a waiting turn logs its reason: a load reader over the bound, a
     scripted clock and `load_wait` 20 min; the log holds 5 lines `turn
     waiting N min in load admission` for N 0, 5, 10, 15 and 20, each with
     the reason (`test/lagrange/loop/load_wait_log_test.exs`).
   - S4 a waiting turn holds no turn slot: the wait of S3; no machine or
     account turn slot is taken at any look
     (`test/lagrange/loop/load_wait_log_test.exs`).
   Then tag the three tests with their scenario ids.
b) Leave FR-9333 as it is; the tests stay untagged.

## Behavior change?

**YES**

The runner logs a load-admission wait each 5 minutes. Already in lane
lgadmit-1220 (`Lagrange.Loop.Accounts`), along with its tests; the IO
exemption and the slot order were already on main.

## Decision

By: orchestrator, under grant 13 of 2026-11-14
Date: 2026-12-24
Rationale: Option a). A turn that waits says why at once and keeps no slot; the product work it blocks for no reason goes on.
