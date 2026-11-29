## Why

At 00:10 MSK on 2026-11-25 (21:10 UTC on 2026-11-24) the orchestrator
planned lanes for RESHER items 16, 17, 13 and 14 and never launched them.
Nothing noticed for 9 hours. The owner's words: "the orchestrator needs a
mechanism with which it cannot forget the plan".

The plan was a markdown file in the orchestrator's home
(/Users/maxsvargal/.claude/orchestrator/plan-1125.md, lines 14-17 hold the
four RESHER lines). Nothing reads it but the session that wrote it, so a
session that compacts, restarts or turns to other work drops it silently.

The loop already has a place for it and checks none of it. The ledger
knows a `plan` kind with the states `open` and `done`
(`packages/lagrange_loop/lib/lagrange/loop/store/ledger_rule.ex:13`), and
the brief prints the open ones (`packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex:261`),
but an entry has no due time and names nothing that would show it started,
and the watch's tick (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:74`)
never reads it.

## Evidence

- The incident: four RESHER lanes planned at 00:10 MSK, none launched
  after 9 hours (owner, 2026-11-25). The plan lines are
  /Users/maxsvargal/.claude/orchestrator/plan-1125.md lines 14-17, on the
  operator's Mac, outside every repository.
- The bridge in use since: ~/.claude/orchestrator/plan-items.tsv on the
  operator's Mac, columns id, due UTC, kind (`lane` or `bridge`),
  host:report path and status, and a waiter that exits with
  `PLAN-OVERDUE` when a due lane has no log or a due bridge is not done.
  It runs only while the orchestrator's session runs it, and it checks a
  log file, not the loop's own record of a start.
- The ledger's plan kind closes only by hand: `done/4` moves it to `done`
  (`packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex:127`), and
  nothing opens an inbox item for an entry that stays open.
- The watch already opens and closes keyed inbox items
  (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:20`,
  `packages/lagrange_loop/lib/lagrange/loop/inbox.ex:99`), reads the
  claims each tick (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1052`),
  and the state reporter already puts every open item on the wire for the
  console (`packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:218`).

## What Changes

- **Plan items are loop records (`coding-loop/FR-876`).**
  `mix lagrange.loop plan add ID --due TIME (--starts CHANGE | --lane NAME | --bridge TEXT)`,
  `mix lagrange.loop plan done ID` and `mix lagrange.loop plan list`
  write and read `plan` ledger entries with the due time and the target
  in their data. An item that names no target, or a `--starts` change the
  base does not hold open, is refused with the reason.
- **The watch raises a missed item (`coding-loop/FR-877`).** At the first
  tick at or after an item's due time, an item with no claim on its
  change, no ledger lane of its name and no done mark opens an inbox item
  `plan:ID` addressed to the orchestrator. The orchestrator does not poll;
  the watch's existing alert path wakes it. The item closes on the tick
  that finds the start.
- **A late item reaches the person (`coding-loop/FR-878`).** An item still
  unmet `plan: [escalate_minutes:]` (default 60) after its due time is
  readdressed to the person and sent once through `on_wait` and
  `LAGRANGE_REACT_ALERT`.
- **Overdue items are visible (`coding-loop/FR-879`).** `status` prints a
  `warning:` line per overdue item, the brief marks them first in its
  plan part, and the state reporter writes a `loop.plan` subject the
  console's Waiting page lists.
- **On time is a figure (`coding-loop/FR-880`).** `mix lagrange.loop
  metrics --weeks N` shows per ISO week the plan items due, the ones
  started by their due time, the share and the escalated count, against a
  target of 95% on time and 0 escalated.

## Non-Goals

- Launching the lane. The watch tells; the orchestrator or the person
  still starts the work.
- A scheduler. Due times are what the orchestrator wrote; nothing orders
  or reorders the plan.
- The bridge file. It stays the operator's until this change lands; task
  4.1 retires it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-876` to `coding-loop/FR-880` (added).

## Metric

- Plan items started by their due time, per ISO week: 0 of 4 on
  2026-11-25 (the incident, observed by the owner, not a timed
  measurement). Target: at least 95% each week.
- Plan items escalated to the person, per week: no baseline. Target: 0.
- Minutes from a missed due time to an inbox item: 540 in the incident.
  Target: at most one watch tick.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Orchestrator` (plan add, done, list),
  `Lagrange.Loop.Store.LedgerRule` (the plan data), `Lagrange.Loop.Watch`
  (the due pass), `Lagrange.Loop.Inbox` (the item and its alert),
  `Lagrange.Loop.Config` (`plan: [escalate_minutes:]`),
  `Lagrange.Loop.Status` (the warning line and the weekly figures),
  `Lagrange.Loop.StateReporter` (the `loop.plan` subject), the
  `lagrange.loop` task (the verbs), the MCP tool list.
- `lagrange_console`: `LagrangeConsole.Waits` lists `loop.plan`.
- The orchestrator skill: write the plan with `plan add`, not a file.
- Related, not dependencies: `raise-an-unseen-item-past-its-age`
  (`coding-loop/FR-573` raises any item by its age; this change raises a
  plan item by its due time), `hand-the-orchestrator-to-a-fresh-session`
  (`coding-loop/FR-196`, the ledger this change extends).
