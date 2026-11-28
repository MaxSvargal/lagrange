## Why

The orchestrator learns that a lane ended, a check-host run ended or a host unit failed only through scripts that live in its own session: 15 waiter scripts (wait1124.sh to wait1124k.sh, wait3.sh, wait4.sh, waitlanes.sh, waitbriefs.sh) poll report files, process lists and the bridge train's events.log every 3 to 5 minutes and keep their "seen" state in a session scratch directory, and healthcheck.sh keeps its alert state in the same kind of directory. A new orchestrator session starts with none of them, so what they would have woken it on is missed until someone looks (owner 2026-11-28 09:50Z, translated: "Automate every possible process on the platform instead of manual steps that vanish with a new orchestrator session; that is not acceptable").

The platform has one queue of things waiting on someone, the loop's inbox (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:20`), and the land queue already opens an inbox item for a returned entry (`packages/lagrange_loop/lib/lagrange/loop/train.ex:121`). But a lane's end, a check-host gate run's end and a failed host unit open none, and `mix lagrange.loop inbox` takes no wait option (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:380`), although the orchestrator skill's cycle is "loop mode `inbox --wait 600`".

## Evidence

- In the last 300 hand decisions (input decisions-tail.tsv, 2026-11-26T12:01Z to 2026-11-28T09:34Z): 42 lines react to a lane's `NAME-DONE` or `NAME-FAILED` marker, 34 to a `LANDED` line, 20 to a `RED` or `HELD-RED` train line; 4 to a host alert or a stopped daemon.
- Input session scripts: 11 one-off waiters wait1124.sh to wait1124k.sh, each with its own hard-coded lane names; waitlanes.sh (report files with a Summary or Hand-back on dev1 and dev2, every 180 s); waitbriefs.sh (running briefs and answer units, every 30 s); healthcheck.sh (steward results, failed system and user units on 130 and 178, the bridge train daemon's pid) with its seen file under a session scratchpad.
- Input plan-items.tsv: 109 of 469 items are due "after-" an event, which a person or the orchestrator re-reads by hand (covered elsewhere, see design.md).

## What Changes

- **`coding-loop/FR-1618`: `inbox --wait` blocks until an item for the caller opens, from a durable cursor.** `mix lagrange.loop inbox --for ADDRESSEE --wait SECONDS` returns as soon as an item addressed to the caller opens or changes after the caller's cursor, prints those items and moves the cursor; it exits 0 with no items when the time runs out. The cursor is a row of the loop store keyed by addressee and client, so a new session reads from where the last one stopped. The watch serves the same call to the MCP client.
- **`coding-loop/FR-1619`: a lane's end is an inbox item.** At each tick the watch reads the lane records of `coding-loop/FR-831` and opens one item `lane:NAME` for the orchestrator when the lane's report has its done or failed marker, or when its process is gone and its report has no marker (`lane_gone`), naming the report path, the marker line and the pushed tip.
- **`coding-loop/FR-1620`: host faults and check-host run ends are inbox items.** The watch opens one item per new fault, keyed by host and unit, for a failed system or user unit on each host of the fleet file, for a land queue with entries and no lander alive past its settle window, and for the end of a recorded `lagrange-lane-gate` run of an orchestrator or lane (exit, run id, seat). An item closes on the first tick that finds the fault gone.

## Non-Goals

- Deciding what to do with an item: the steward's grants (`read-the-stewards-standing-grants-from-one-table`) and the lane review (`review-a-lane-hand-back-and-queue-it-by-the-steward`) stay as approved.
- Plan items and holds due on an event: approved `raise-a-plan-item-when-the-event-it-waits-for-happens` and `lift-a-hold-on-the-event-its-lift-condition-names`.
- The delivery figures and their thresholds: approved `print-the-delivery-vitals-and-alert-on-thresholds`.
- Reading the bridge train's events.log after its retirement: the items of a returned or landed entry come from the platform queue (`packages/lagrange_loop/lib/lagrange/loop/train.ex:121`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1618`, `coding-loop/FR-1619` and `coding-loop/FR-1620`.

## Metric

- `hand_waiter_scripts`: session scripts the orchestrator runs to learn of an event: 16 on 2026-11-28 (15 waiters and healthcheck.sh). Target 0.

## Impact

- Package `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/inbox.ex` (a cursor and a wait), `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (three tick readers), `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` (`inbox --wait --for`), a store resource for the cursor, and tests in `packages/lagrange_loop/test/lagrange/loop/orchestrator_items_test.exs`.
- The fleet file of `describe-the-host-fleet-in-one-file` is read for the hosts; no host file changes.
- The orchestrator skill's cycle text changes in a later person edit (it already says `inbox --wait 600`).

## Consumers

- The orchestrator session of the Lagrange and RESHER loops: `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` gains `inbox --wait`, which replaces the 15 waiter scripts of the input.
- The steward (`packages/lagrange_loop/lib/lagrange/loop/steward.ex`): reads the same items for its lane review and lift rules.
- The console's inbox view (`watch-the-platform-from-a-console-app`): shows the new item kinds.

Cost: about 4 tasks in `lagrange_loop`, one store resource and migration, and an ssh read per fleet host per tick for the unit list.
Escape hatch: `inbox` without `--wait` prints as today; a fleet host the watch cannot reach opens one `host_unreachable` item and nothing else.
