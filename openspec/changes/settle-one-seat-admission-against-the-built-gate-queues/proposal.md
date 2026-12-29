## Why

The approved change `admit-every-gate-run-through-one-seat` (approved
2026-11-18, priority 15, 0 of 8 tasks) replaces every way a gate run gets
onto a machine with one compiled seat holding a CPU and a memory capacity
(`gates/FR-056`,
`openspec/changes/admit-every-gate-run-through-one-seat/proposal.md:34`),
REMOVES the gate slot pool `testing/FR-1181` and the arrival order
`testing/FR-1277`
(`openspec/changes/admit-every-gate-run-through-one-seat/proposal.md:52`),
and supersedes several approved changes, `admit-pre-compile-gate-waiters-in-arrival-order`
among them
(`openspec/changes/admit-every-gate-run-through-one-seat/proposal.md:65`).

Since then the superseded mechanisms were built and newer approved changes
build on them:

- `testing/FR-1317` (pre-compile arrival order, 2 of 3 tasks) is
  `Gatehouse.GateSlot.Arrival` in `packages/gatehouse/priv/mix/gate_slot.exs:26`,
  the file the one seat deletes.
- `testing/FR-1408` and `testing/FR-1409` (`admit-a-starved-heavy-run-within-a-bound`,
  9 of 10) admit by the five-minute load against the seat's ceiling
  (`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:157`,
  `packages/gatehouse/lib/gatehouse/heavy_run.ex:156`) and hold the slot pool
  of `testing/FR-1181`
  (`openspec/changes/admit-a-starved-heavy-run-within-a-bound/specs/testing/spec.md:13`),
  not a capacity.
- `testing/FR-1247` (`spend-a-gates-wall-time-on-its-idle-cores`, 13 of 14)
  sends a precommit to the loop host after a wait for a slot of
  `testing/FR-1181`
  (`openspec/changes/archive/2026-12-29-spend-a-gates-wall-time-on-its-idle-cores/specs/testing/spec.md:120`).
- `testing/FR-1414` to `FR-1417` (named seat holders, 6 of 7) read the
  `HeavyRun` port seats (`packages/gatehouse/lib/gatehouse/heavy_run/records.ex:103`)
  the one seat deletes.
- Approved after it and unbuilt: `testing/FR-1490` (every ticket admits on
  the recorded seat count,
  `openspec/changes/admit-every-heavy-ticket-on-the-recorded-seat-count/specs/testing/spec.md:3`),
  `testing/FR-1518` and `deployment/FR-574` (whole-suite runs in the heavy
  queue), `deployment/FR-533` and `deployment/FR-560` (lane-gate runs wait
  instead of exit 75), `testing/FR-1500` and `FR-1501` (route by duration
  at load). Each adds to the queues the one seat removes.

The two approved directions cannot both be built: one deletes what the
other extends.

## What Changes

- **One status names every wait (`gates/FR-086`).** `mix gatehouse.heavy
  status` lists, beside the heavy tickets, every gate run waiting for a
  slot (`testing/FR-1181`) and every pre-compile waiter (`testing/FR-1317`)
  with its place, its holder and how long it has waited. This is the part
  of `gates/FR-057` the built mechanisms lack.
- After approval, an `scr/` file on `admit-every-gate-run-through-one-seat`
  withdraws `gates/FR-056`, `FR-058`, `FR-059`, its REMOVED block and its
  supersede list, and keeps `gates/FR-057` (as `gates/FR-086`) and
  `gates/FR-060` (offload and hand-back as routing targets).

## Owner question

- (a) Recommended: keep the built stack (slot pool, heavy queue, load
  ceiling, lane-gate queue) and take from the one seat only the single
  status view (this draft) and the routing targets. Cost: the six
  mechanisms stay; each already has its tests.
- (b) Keep the one seat as approved: hold the approved unbuilt changes that
  extend the queues it deletes (`FR-1490`, `FR-1518`, `FR-533`, `FR-560`,
  `FR-1500`) until it lands, and rebuild `FR-1317`, `FR-1408`, `FR-1247`
  and `FR-1414` on it.
- (c) Keep both: lanes go on building on mechanisms an approved change
  deletes.

## Non-Goals

- Changing any approved change's text; the SCR follows the owner's answer.
- Seat placement between hosts (`testing/FR-1347`, `coding-loop/FR-723`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-086` added.

## Impact

- `packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex`, `packages/gatehouse/priv/mix/gate_slot.exs`.
