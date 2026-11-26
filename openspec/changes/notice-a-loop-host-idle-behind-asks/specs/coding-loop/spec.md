## ADDED Requirements

### Requirement: `coding-loop/FR-431` - a host idle while prioritized work waits on asks opens one item

On each tick the watch SHALL measure the host's use as the larger of two shares: the 5-minute load average over the cores the loop's limit counts (`System.schedulers_online/0`), and the live loops over the loop's limit (`Lagrange.Loop.Limits.limit/1`). A change SHALL count as parked when it is approved, sets `priority:` in the base, and has a run that waits on an answer to its ask. The tick SHALL be idle behind asks when the use is below `loop: [health: [idle_use:]]` (default 0.5) and at least one change has been parked at least `loop: [health: [parked_minutes:]]` (default 30), counted from its oldest waiting ask. On such a tick the watch SHALL keep one open item of kind `host_idle` addressed to the orchestrator, keyed by the repository, whose question reads `host idle: K changes parked on asks, top cause ID SHAPE (M asks)`: K the parked changes, and ID, SHAPE and M the cause item of `coding-loop/FR-423` (or the ask group, when no cause spans two changes) with the most waiting asks, SHAPE cut at 80 bytes. Its recommended answer SHALL be that cause's recommended answer. A later idle tick SHALL revise the item in place and open no second one; the first tick that is not idle behind asks SHALL close it. A load the watch cannot read SHALL count as a share of 0 for the load, so the live-loop share decides, and SHALL write one `warning:` line to standard error per watch process. With `parked_minutes: nil` the watch SHALL open no `host_idle` item.

#### Scenario: the 2026-11-14 host {#coding-loop/FR-431/S1}
- **GIVEN** 16 cores, a limit of 16, a load average of 5, 3 live loops, and 12 prioritized changes whose runs wait on asks for 45 minutes, 47 of the asks in one cause
- **WHEN** the watch ticks
- **THEN** one `host_idle` item for the orchestrator reads `host idle: 12 changes parked on asks, top cause` followed by the cause's ID, its shape and `(47 asks)`, and carries the cause's recommended answer

#### Scenario: a busy host opens nothing {#coding-loop/FR-431/S2}
- **GIVEN** the same parked changes and a load average of 4, but 12 live loops against a limit of 16
- **WHEN** the watch ticks
- **THEN** no `host_idle` item opens, because the live-loop share is 0.75

#### Scenario: below the parked threshold, and unprioritized work {#coding-loop/FR-431/S3}
- **GIVEN** a load average of 2 on 16 cores, no live loop, one prioritized change parked for 29 minutes and one approved change without `priority:` parked for 3 hours
- **WHEN** the watch ticks
- **THEN** no `host_idle` item opens; two minutes later the next tick opens one with `1 changes parked`

#### Scenario: one item, revised, then closed {#coding-loop/FR-431/S4}
- **GIVEN** an open `host_idle` item
- **WHEN** the watch ticks twice more with one more parked change, and then the cause is answered and the next tick finds no parked change
- **THEN** one item stays open through the two ticks with the new count, and the last tick closes it

#### Scenario: an unreadable load {#coding-loop/FR-431/S5}
- **GIVEN** a host whose load average cannot be read, no live loop and a change parked for an hour
- **WHEN** the watch ticks three times
- **THEN** a `host_idle` item opens on the first tick and one `warning:` line names the unread load

### Requirement: `coding-loop/FR-432` - `metrics` counts the minutes a host sat idle behind asks

`mix lagrange.loop metrics` SHALL show, for each UTC day and in the total row, `idle_parked_minutes`: the minutes `host_idle` items were open, counted from each item's opening to its closing or to now, with a period over midnight split between the two days. The minutes before an item opens (the `parked_minutes` threshold) SHALL NOT count, so the figure's target is 0. A day with idle-parked minutes SHALL NOT be marked `unattended`. `--json` SHALL carry the figure in each row.

#### Scenario: a day's figure {#coding-loop/FR-432/S1}
- **GIVEN** a `host_idle` item opened at 10:00 and closed at 13:20, and another opened at 22:00 and still open with the clock at 23:00
- **WHEN** `metrics --days 1 --json` runs
- **THEN** the day shows `idle_parked_minutes` 260 and is not `unattended`

#### Scenario: over midnight {#coding-loop/FR-432/S2}
- **GIVEN** a `host_idle` item open from 23:30 to 00:45 of the next day
- **WHEN** `metrics --days 2 --json` runs
- **THEN** the first day shows 30 minutes and the second 45

### Requirement: `coding-loop/FR-433` - one answer resolves every ask of a cause

`mix lagrange.loop answer --cause ID TEXT` SHALL answer, with TEXT, every waiting run that the cause item ID of `coding-loop/FR-423` covers at the moment it runs, each run as `answer RUN TEXT` would, and SHALL print one line per run with its outcome and a total. It SHALL record one `intervention` event for the command (`coding-loop/FR-275`) and, on each answered run, the cause ID. A run that stopped waiting since the item was listed SHALL be skipped and named. An ID that names no open cause or ask group SHALL exit 1 and answer nothing. A run whose ask is addressed to the person SHALL be answered only when the actor is the person.

#### Scenario: 47 asks, one answer {#coding-loop/FR-433/S1}
- **GIVEN** a cause item covering 47 waiting runs of 12 changes, all addressed to the orchestrator
- **WHEN** `answer --cause ID continue --by orchestrator` runs
- **THEN** all 47 runs are answered `continue`, one `intervention` event is recorded, each run names the cause ID, and the next `inbox` has no item of that cause

#### Scenario: a run that moved on is skipped {#coding-loop/FR-433/S2}
- **GIVEN** a cause item of 3 runs, one of which was answered on its own after the inbox was read
- **WHEN** `answer --cause ID continue` runs
- **THEN** two runs are answered and the third is named as no longer waiting

#### Scenario: an unknown cause {#coding-loop/FR-433/S3}
- **GIVEN** no open cause or ask group with ID `00000000`
- **WHEN** `answer --cause 00000000 continue` runs
- **THEN** it exits 1, names the ID and answers no run

#### Scenario: a person's ask in the cause {#coding-loop/FR-433/S4}
- **GIVEN** a cause item covering 2 runs addressed to the orchestrator and 1 addressed to the person
- **WHEN** `answer --cause ID continue --by orchestrator` runs
- **THEN** the two orchestrator runs are answered and the person's run is named as left for the person

### Requirement: `coding-loop/FR-434` - `react` answers a host-idle cause only under a standing grant

`mix lagrange.loop react` SHALL, for each open `host_idle` item of its repository, look up the host's policy (`coding-loop/FR-365`) for an entry of action `answer` for that repository whose trigger holds `kind: "host_idle"` and the item's top cause shape under `shape:`, and whose `limits:` give `answer:` a text TEXT that, when the asks' items record options, is one of them. On a match it SHALL answer the cause as `answer --cause ID TEXT --by orchestrator` would, append one row to the decision log naming the item, the policy entry, the command and its outcome, and print the row. With no match, an unreadable policy file, or a cause that holds an ask addressed to the person, it SHALL answer nothing and SHALL send the item through the alert channel of `coding-loop/FR-356` once, then once an hour while it stays open. It SHALL act on one `host_idle` item at most once per opening of that item.

#### Scenario: a granted answer {#coding-loop/FR-434/S1}
- **GIVEN** an open `host_idle` item whose top cause is an overflow ask shape covering 47 runs, and a policy file with such an entry for that shape and `answer: "continue"`
- **WHEN** `react` runs twice
- **THEN** the first pass answers the 47 runs `continue` and appends one decision-log row; the second pass does nothing

#### Scenario: no grant raises the alarm {#coding-loop/FR-434/S2}
- **GIVEN** the same item and a policy file with no entry for its shape
- **WHEN** `react` runs, and again 20 minutes later, and again 61 minutes after the first
- **THEN** no run is answered, and the item is sent to the alert channel twice in all

#### Scenario: a grant that does not fit is refused {#coding-loop/FR-434/S3}
- **GIVEN** an entry whose answer `merge` is not among the options the cause's asks record
- **WHEN** `react` runs
- **THEN** no run is answered and the item is sent to the alert channel naming the unmatched answer

### Requirement: `coding-loop/FR-435` - the orchestrator reads a host-idle item first

The orchestrator brief (`Lagrange.Loop.Orchestrator`) SHALL print an open `host_idle` item first among the items, before every ask and other item whatever their age, with its question, its recommended answer and the command `mix lagrange.loop answer --cause ID TEXT`. The orchestrator skill SHALL make the first step of every report cycle reading that item: answer its top cause when a standing grant of the person covers the answer, and otherwise put it first in the question batch with the pick and the count of parked changes; and it SHALL report the day's `idle_parked_minutes` beside the other figures it reports.

#### Scenario: the brief leads with the idle host {#coding-loop/FR-435/S1}
- **GIVEN** an orchestrator ask opened at 08:00 and a `host_idle` item opened at 11:00
- **WHEN** the orchestrator brief is printed
- **THEN** the `host_idle` line comes first, with its recommended answer and the `answer --cause` command

#### Scenario: the skill's cycle starts with it {#coding-loop/FR-435/S2}
- **GIVEN** the shipped orchestrator skill
- **WHEN** its cycle section is read
- **THEN** its first step names the `host_idle` item, `answer --cause` under a standing grant, and the question batch otherwise
