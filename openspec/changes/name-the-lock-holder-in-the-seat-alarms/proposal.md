## Why

The seat-idle item (`coding-loop/FR-564`) and the seat-busy item (`coding-loop/FR-2132`) tell the orchestrator that a seat runs below its target and name the top idle cause and the decision that fills most slots. On 2026-12-15 about 20 RESHER changes waited on locks held for one change, `24-add-purchase-orders`, and the items said only "claim" (`packages/lagrange_loop/lib/lagrange/loop/seat.ex:537`; before `coding-loop/FR-10155`, "gate_wait"). The one act that frees the slots, finishing, landing or splitting that one change, was not on the item: the orchestrator had to read the watch's waiting list by hand.

## Evidence

- 178 loop DB `lagrange_loop_gate`, RESHER waiting reasons, 2026-12-15 08:41Z: about 20 lines "held by loop:/home/gate/loops/resher for change 24-add-purchase-orders".
- The open seat items of that hour named the cause and minutes only.

## What Changes

- **Name the holder (`coding-loop/FR-10156`).** `Lagrange.Loop.Seat.holder/1` picks, from the watch's waiting lines, the holder (its change when the line names one) whose locks the most changes wait on. The seat-idle and seat-busy items append "N changes wait on locks held by H: <up to 3 locks>" to their reason and carry `holder` in their data. The existing inbox and push path delivers it; no new alarm.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-10156` (added); it extends the items of `coding-loop/FR-564` and `coding-loop/FR-2132`.

## Non-Goals

- A new alarm or channel: the seat items already reach the inbox and the push.
- Acting on the holder: the orchestrator decides.

## Metric

- Seat items whose top cause is `claim` and that name no holder: target 0.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/seat.ex`: `holder/1`, `item/5`, `busy_item/4`.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: passes the waiting lines to `busy_item`.
- `packages/lagrange_loop/test/lagrange/loop/seat_wait_cause_test.exs`.
