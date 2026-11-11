## ADDED Requirements

### Requirement: `coding-loop/FR-271` - a waiting change's item names the root cause it waits on

The watch SHALL give each approved change it does not start a waiting
reason that names why the blocker is still open. For a dependency that
has no open task and is not archived, the reason SHALL say so. For a
dependency that is a draft, it SHALL say that. For a dependency that
itself waits, it SHALL name that dependency's own cause. For a claim held
by the watch's own loop whose unit the watch cannot confirm as alive, it
SHALL name the unit and its state. An approved change whose code loop
ended failed or stalled, and which the watch does not start again, SHALL
wait with a reason that names the loop, its outcome and when it ended.
It SHALL NOT drop out of the waiting list.

#### Scenario: a dependency finished but not archived {#coding-loop/FR-271/S1}
- **GIVEN** approved change B that depends on approved change A, and A has every task ticked and is not archived
- **WHEN** the watch ticks
- **THEN** B's open `wait` item reads that B waits on A, which has no open task and is not archived

#### Scenario: a chain names the first cause {#coding-loop/FR-271/S2}
- **GIVEN** approved C that depends on approved B, which depends on draft A
- **WHEN** the watch ticks
- **THEN** C's reason names B and that B waits on A, a draft

#### Scenario: a failed loop's change stays in the list {#coding-loop/FR-271/S3}
- **GIVEN** approved change D whose only code loop ended `failed`
- **WHEN** the watch ticks
- **THEN** D starts no loop, and D's open `wait` item names that loop's id, the outcome `failed` and its end time

### Requirement: `coding-loop/FR-272` - a loop idle with work opens one stall item and says so once

The watch SHALL treat a tick as stalled when all of these hold: nothing
started and nothing was planned; at least one change waits; no live
loop is confirmed alive; and the last loop start, loop end or opening of
a waiting item is at least `loop: [health: [stall_minutes:]]` old
(default 30). A loop is confirmed alive when its unit is active or its
owner process answers. When the unit cannot be read, the loop SHALL
stay live but SHALL NOT be confirmed alive.

On a stalled tick, the watch SHALL keep one open item of kind `stall`
addressed to the orchestrator. The item SHALL list each waiting change
with its reason, and the red base when `coding-loop/FR-274` reports one.
When it opens the item, it SHALL run `on_wait` once and write one line
beginning `warning:` to its standard error. A later stalled tick SHALL
NOT open a second item, run `on_wait` again or repeat the line. On the
first tick that is not stalled, the watch SHALL close the item. With
`stall_minutes: nil` it SHALL open no stall item.

#### Scenario: no item before the threshold, one after {#coding-loop/FR-272/S1}
- **GIVEN** an approved change waiting on a draft dependency, no live loop, the last loop start 29 minutes ago and its waiting item opened then, and `stall_minutes: 30`
- **WHEN** the watch ticks, and ticks again two minutes later
- **THEN** the first tick opens no `stall` item, and the second opens one that names the change and its reason, runs `on_wait` once and writes one `warning:` line

#### Scenario: later ticks repeat nothing {#coding-loop/FR-272/S2}
- **GIVEN** an open `stall` item and the same waiting changes
- **WHEN** the watch ticks three more times
- **THEN** one `stall` item stays open, `on_wait` ran once in all, and the `warning:` line was written once

#### Scenario: the item closes when work moves {#coding-loop/FR-272/S3}
- **GIVEN** an open `stall` item
- **WHEN** the blocker clears and the next tick starts a loop
- **THEN** the `stall` item is closed

#### Scenario: an unreadable unit does not hide a stall {#coding-loop/FR-272/S4}
- **GIVEN** one live loop owned by a unit, started 40 minutes ago, a `systemctl` that exits 1 for it, and a change that has waited since then with `stall_minutes: 30`
- **WHEN** the watch ticks
- **THEN** the loop stays live and keeps its claim, and a `stall` item opens that names the unit as unreadable

#### Scenario: a long gate in a live unit is not a stall {#coding-loop/FR-272/S5}
- **GIVEN** one live loop whose unit `systemctl` reads as `active`, which has recorded no event for two hours, and waiting changes
- **WHEN** the watch ticks
- **THEN** no `stall` item opens

### Requirement: `coding-loop/FR-273` - a failed loop unit is released, retried, then parked with its log tail

When the unit of a live code loop is no longer active and the loop
recorded no `loop_ended`, the watch SHALL do four things:
- record the unit's result, its main exit status and the last
  `loop: [health: [tail_lines:]]` lines of its journal (default 40) on
  the loop's `orphaned` event, or `unavailable` with the error when a
  read fails;
- finish the loop `failed`;
- release the watch's claim on each of the loop's changes;
- start the change again from its branch, up to
  `loop: [health: [unit_retries:]]` times (default 1).

When the retries are used up, the watch SHALL start the change no more.
It SHALL open one item addressed to the orchestrator that names the
change, the unit, the result and the tail, and that gives the command to
continue the change by hand, and it SHALL run `on_wait` once for that
item. A loop whose owner is a process keeps the limit of
`coding-loop/FR-015`.

#### Scenario: a first failure is recorded, released and retried {#coding-loop/FR-273/S1}
- **GIVEN** a live code loop of change C whose unit `systemctl` reads as `failed` with result `exit-code`, a journal whose last line is `** (RuntimeError) boom`, and `unit_retries: 1`
- **WHEN** the watch ticks
- **THEN** the loop is `failed`, its `orphaned` event holds the result and a tail that ends in `** (RuntimeError) boom`, the claim on C is released, and a new loop of C starts from the failed loop's branch

#### Scenario: a second failure parks the change {#coding-loop/FR-273/S2}
- **GIVEN** change C whose two code loops both ended through failed units, and `unit_retries: 1`
- **WHEN** the watch ticks twice
- **THEN** no loop of C starts, one item for the orchestrator names C, the unit and the tail, and `on_wait` ran once

#### Scenario: an unreadable journal still parks {#coding-loop/FR-273/S3}
- **GIVEN** a failed unit and a `journalctl` that exits 1
- **WHEN** the watch ticks
- **THEN** the `orphaned` event's tail reads `unavailable` with the error, and the loop is released as in S1

### Requirement: `coding-loop/FR-274` - a base red past a threshold opens an item

On the first tick that finds the red marker of `coding-loop/FR-238`
after a green one, the watch SHALL record a `base_red` event with the
marker's sha and reason. On the first tick that finds no marker after a
`base_red`, it SHALL record a `base_green` event. While the base has
been red for `loop: [health: [red_minutes:]]` or longer (default 120),
counted from that `base_red`, the watch SHALL keep one open item
addressed to the orchestrator. The item SHALL name the sha, the time the
base turned red, the marker's reason, and how many commits `green` is
behind the base when `green` exists. The watch SHALL run `on_wait` once
when it opens the item, and SHALL close the item on `base_green`. With
`red_minutes: nil` it SHALL open no item; the events stay.

#### Scenario: red under the threshold opens nothing {#coding-loop/FR-274/S1}
- **GIVEN** a mirror marker `abc123\tlog /srv/x.log` first seen 60 minutes ago, and `red_minutes: 120`
- **WHEN** the watch ticks
- **THEN** one `base_red` event exists and no red base item is open

#### Scenario: red past the threshold opens one item {#coding-loop/FR-274/S2}
- **GIVEN** the same marker first seen 121 minutes ago
- **WHEN** the watch ticks twice
- **THEN** one item names `abc123`, the time the base turned red and `/srv/x.log`, and `on_wait` ran once

#### Scenario: green closes it {#coding-loop/FR-274/S3}
- **GIVEN** an open red base item
- **WHEN** the marker is removed and the watch ticks
- **THEN** a `base_green` event is recorded and the item is closed

### Requirement: `coding-loop/FR-275` - `metrics` prints the loop's autonomy per day

`mix lagrange.loop metrics [--days N] [--json]` SHALL print one row per
UTC day for the last N days (default 7) and a total row. Each row SHALL
show:
- the hours idle with work: the time `stall` items covered, counted from
  each item's `since`;
- the hours of red base: from each `base_red` to the next `base_green`,
  or to now;
- the failed units;
- the distinct parked changes;
- the manual interventions.

A period that crosses midnight SHALL be split between the two days. The
commands `answer`, `release --force`, `pause`, `resume`, and `run`
without `--loop` SHALL each record one `intervention` event with the
command. A day with no interventions, no stall time and no failed unit
SHALL be marked `unattended`. `--json` SHALL print the same rows as a
list of maps.

#### Scenario: a day's figures {#coding-loop/FR-275/S1}
- **GIVEN** on one day a `stall` item that covered 02:00 to 05:30, a `base_red` at 22:00 with no `base_green` and the clock at 23:00, one `orphaned` event with a unit, and one `intervention` event
- **WHEN** `metrics --days 1 --json` runs
- **THEN** the day shows 3.5 idle hours, 1.0 red hours, 1 failed unit, 1 intervention, and is not `unattended`

#### Scenario: a period over midnight is split {#coding-loop/FR-275/S2}
- **GIVEN** a `stall` item that covered 23:00 to 01:00 of the next day
- **WHEN** `metrics --days 2` runs
- **THEN** each of the two days shows 1.0 idle hour

#### Scenario: a manual command counts {#coding-loop/FR-275/S3}
- **WHEN** `mix lagrange.loop resume` runs
- **THEN** one `intervention` event with the command `resume` is recorded, and that day is not `unattended`
