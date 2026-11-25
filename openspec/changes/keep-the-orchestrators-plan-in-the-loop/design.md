## Evidence

- Incident, 2026-11-25 (owner): the orchestrator planned lanes for RESHER
  16, 17, 13 and 14 at 00:10 MSK and never launched them; 9 hours passed
  before anyone saw it. The plan lines were
  /Users/maxsvargal/.claude/orchestrator/plan-1125.md lines 14-17, a
  markdown file in the orchestrator's home that nothing checks.
- Bridge in use now: ~/.claude/orchestrator/plan-items.tsv on the
  operator's Mac (columns id, due UTC, kind `lane` or `bridge`,
  host:report path, status) and a waiter that exits with `PLAN-OVERDUE`
  when a due lane has no log or a due bridge is not done. It proves the
  check is small, and it shows its two gaps: it lives only as long as the
  orchestrator's session, and "has a log" is a file on one host, not a
  record the loop keeps.
- The ledger kind exists with no due time: `"plan" => ["open", "done"]`
  (`packages/lagrange_loop/lib/lagrange/loop/store/ledger_rule.ex:13`);
  an entry's free-form `data` map
  (`packages/lagrange_loop/lib/lagrange/loop/store/ledger_entry.ex:63`)
  can carry the due time and the target without a migration.
- The task already uses the word: `["plan", change]` runs a plan run
  (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:354`), and the
  ledger verbs sit beside it
  (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:449`).
- The watch already holds every fact the check needs in its tick: the
  claims (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1052`), the
  keyed inbox items it opens and closes
  (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:20`,
  `packages/lagrange_loop/lib/lagrange/loop/inbox.ex:99`), and the alert
  path through `on_wait` (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:48`)
  and `LAGRANGE_REACT_ALERT`
  (`packages/lagrange_loop/lib/lagrange/loop/idle_red_alarm.ex:148`).
- The console lists the kinds `loop.hold`, `loop.ask` and `loop.item`
  (`apps/lagrange_console/lib/lagrange_console/waits.ex:8`); the state
  reporter writes the items (`packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:218`).

## Context

A plan item is a promise with a time: "lane X starts by 01:00 UTC". The
orchestrator writes it and then may forget it. Whatever checks it must run
without the orchestrator, so it runs in the watch, which ticks on every
loop host whether a session is open or not.

## Goals / Non-Goals

Goals: an item cannot be written without saying what start fulfils it; a
missed item is raised by the watch at its due time and reaches the person
when it stays missed; the on-time share is measured weekly.

Non-goals: starting the work, ordering the plan, replacing the inbox.

## Decisions

- **D1. The record is the ledger's plan entry.** `plan add ID` writes the
  `plan` entry `ID` through `Orchestrator.put/5` with
  `data: %{"due" => ISO8601 UTC, "target" => "change:NAME" | "lane:NAME" | "bridge"}`
  and the text (the change, the lane name or the bridge text). `plan done ID`
  is `Orchestrator.done/4`. `plan list` prints the open entries, due time,
  target and state (`waiting`, `started`, `overdue`, `escalated`),
  `--all` with the done ones. No new resource: the ledger already carries
  person, surface, session and rev. Alternative rejected: a new Ash
  resource, which would copy the ledger's write rules.
- **D2. The verbs win over a change named `add`, `done` or `list`.** The
  `plan add`, `plan done` and `plan list` clauses come before
  `["plan", change]`. No change directory is named `add`, `done` or
  `list` (checked on 2026-11-25), and `plan add` refuses such a change
  name, so the plan run loses nothing.
- **D3. Write-time refusal.** `plan add` is refused, naming the fix, when
  `--due` is missing or not an ISO 8601 time; when none or more than one of
  `--starts`, `--lane` and `--bridge` is given; when `--starts CHANGE`
  names no change directory on the base or one whose status is not
  `approved` or `in-progress`; when `--lane NAME` is not a lane name
  (`[a-z0-9][a-z0-9-]*`); or when `--bridge` is empty. A due time in the
  past is accepted: the next tick raises it at once, which is what a late
  plan needs.
- **D4. What counts as started.** A `change:` item is started when the
  change has a claim (`Claims.read/1`) or a live loop runs it; a `lane:`
  item when the ledger holds a `lane` entry of that name in any state; a
  `bridge` item only by `plan done`. Every item is met by `plan done`.
  The first tick that sees an item started records one `plan_started`
  event with the time and the due time, keyed by item, so a restart does
  not count it twice.
- **D5. The due pass runs in the tick.** After `Inbox.withdraw` the watch
  reads the open plan entries of its root. For each one past due and not
  started it opens the inbox item with key `plan:ID`, kind `plan`,
  addressed to the orchestrator, reason naming the target and minutes
  late, and records `plan_missed` once. It closes the `plan:` items whose
  entry is started or done (`Inbox.close(root, "plan:", keep)`). The
  orchestrator does not poll: the item reaches it through the same alert
  path as every other item.
- **D6. Escalation.** When an item is still open
  `plan: [escalate_minutes:]` (default 60) after its due time, the watch
  revises the inbox item to the person, sends it once through
  `Inbox.alert/3` (`on_wait`) and the `LAGRANGE_REACT_ALERT` command, and
  records `plan_escalated` keyed by item. With neither channel set it
  records `alert_unrouted` and `status` prints a `warning:` line. When
  `coding-loop/FR-573` is built, its repeat applies to this item like any
  other person item; this change sends once.
- **D7. Visibility.** `status` prints one `warning: plan ID overdue N min
  (TARGET)` line per overdue item. The brief's plan part lists overdue
  items first with their minutes late. The state reporter writes a
  `loop.plan/ID` subject with `due`, `target`, `state` and `addressee`
  for every open plan entry, and the console adds `loop.plan` to its
  waiting kinds with the command `mix lagrange.loop plan done ID`.
- **D8. Weekly figure.** `metrics --weeks N` gains, per ISO week by due
  time: `plan due`, `on time` (a `plan_started` or done at or before the
  due time), the share, and `escalated`. A week whose share is under 95%
  or whose escalated count is over 0 carries `!` after the column, as the
  per-change rows do.
- **D9. One repository per watch.** A plan item is written in the checkout
  of the repository whose watch must check it: a RESHER lane is planned
  in the RESHER checkout, so the RESHER watch checks it. A `lane:` item
  for a lane outside any loop repository is written as a `bridge` item
  until that lane writes its ledger entry.

## Risks / Trade-offs

- A watch that is down raises nothing. The state reporter's subject still
  shows the due time, and the console's machine page already shows a
  stopped watch; this change does not add a second watcher.
- The orchestrator might write a lane entry and not start the lane. The
  lane entry is the orchestrator's own claim; the lane's hand-back and the
  lane ledger states cover the rest.

## Migration Plan

No schema change. Existing `plan` entries with no `due` are listed and
never raised. The bridge file is retired in task 4.1 after the first
week of figures.

## Open Questions

- Default `escalate_minutes` of 60 against the incident's 9 hours. A
  shorter default (30) wakes the person more often at night. Recommended:
  60, the same default as `coding-loop/FR-573`.
