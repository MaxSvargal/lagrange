## Why

The owner asked on 2026-11-25 for proposals to move the orchestrator's routine into the platform and hand it to the steward. The orchestrator keeps a holds register by hand, `~/orch/stewardize-in/holds.md` (637 lines): every hold, pause, held queue entry or claim it places, with its lift condition in words. Each orchestration cycle it rereads the file, compares it with the loop and the train queue, and lifts what is due. MEASURED 2026-11-25: 369 lines of that file state a lift condition, and 184 of those name an event, not a time or a load: a lane's `-DONE` line, a train `LANDED` or `RED`, a change landing or archived on main, a green verdict. Since 2026-11-22 the orchestrator logged 19 hold rows, 28 pause and resume rows and 41 requeue rows (lane stewardize-1125, `~/orch/stewardize-1125.md`); by its own count 36 holds, 24 pauses and resumes and 15 requeues.

Approved `hold-work-only-for-its-own-cause-and-say-so` gives every loop hold a lift condition the watch checks, but the conditions are a duration, a time, a load or a resume (`openspec/changes/hold-work-only-for-its-own-cause-and-say-so/specs/coding-loop/spec.md:118`). A hold's `lifts` is free text on the store row (`packages/lagrange_loop/lib/lagrange/loop/store/hold.ex:46`); only the limit hold parses it, for a time (`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:69`). The targets are loop objects (`all`, `loop:`, `change:`, `breaker:`, `stream:`, `packages/lagrange_loop/lib/lagrange/loop/store/hold.ex:5`); a held lane, a held queue entry or a held draft has no row at all.

## What Changes

- **`coding-loop/FR-906`: a hold may wait for an event and may name what follows its lift.** `pause` takes `--until-event EVENT` with the events `on-base:REF` (the ref's tip is an ancestor of the base), `verdict:REF:green|red` (a verdict stream row for the ref's tip), `lane:NAME:done|failed` (the lane record of `coding-loop/FR-831` with its exit and report marker), `archived:CHANGE` and `item:KEY:closed`; and `--then ACT` with one act of the steward's kinds (`requeue BRANCH`, `resume TARGET`, `lane_start PLAN`) or none. `pause` gains the targets `--lane NAME`, `--entry BRANCH` (a queued landing entry) and `--draft CHANGE`, stored as `lane:`, `entry:` and `draft:`. A hold with an event stores it parsed; `status` lists each hold with its condition and the value last read.
- **`coding-loop/FR-907`: the steward lifts an event hold when its event happens and does what follows only under a grant.** Each pass the steward reads the open event holds, checks each event against the base, the verdict stream, the lane records and the inbox, and lifts a met one with `lifted_by: steward`, an event naming the condition and what it read, and an audit row naming its grant (kind `hold_lift`, `coding-loop/FR-904`). It then runs the hold's `--then` act only when a grant covers that act's kind; otherwise it opens one item for the orchestrator naming the lifted hold and the act. An event hold open past 24 hours with its event unmet is named in the steward's daily digest.

## Non-Goals

- Holds on a time, a load or a resume: approved `coding-loop/FR-444` keeps them.
- Deciding to place a hold: the orchestrator or the loop places it; the steward lifts it.
- The train queue's own held entries while the queue is a host script; the platform train of the draft keep-one-train-in-flight (on lane train34-1125) names its holds as `entry:` targets once it lands.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-906` and `coding-loop/FR-907`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/store/hold.ex`: the parsed event, the `then` act and the new targets (one migration).
- `packages/lagrange_loop/lib/lagrange/loop/steward.ex`: the hold pass.
- `packages/lagrange_loop/lib/lagrange/loop/steward/hold_events.ex` (new): reading each event.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: `--until-event`, `--then` and the new targets of `pause`; the hold lines of `status`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/steward_hold_events_test.exs` (new).

The app touched is `lagrange_loop`; the modules are `Hold`, `Steward` and `HoldEvents`.

## Consumers

- The steward on the loop host, through `packages/lagrange_loop/lib/lagrange/loop/steward.ex`.
  Cost: one read of the base refs, the verdict stream and the lane records per pass.
  Escape hatch: `resume TARGET` lifts any hold by hand, as today.
- The orchestrator session, through `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`.
  Cost: it places a hold with a parsed event instead of a line in its register.
  Escape hatch: a hold with `--until-resumed` stays a hand hold.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Hold, pause, resume and requeue rows the orchestrator logs per day | 22 (88 rows, 2026-11-22 to 11-25) | 3 |
| Minutes from an event to the lift of the hold waiting for it | one orchestrator cycle, unbounded overnight | one steward pass (5) |
| Lift conditions kept only in a hand register | 369 lines | 0 |
