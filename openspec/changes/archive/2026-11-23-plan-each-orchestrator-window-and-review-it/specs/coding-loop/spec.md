## ADDED Requirements

### Requirement: `coding-loop/FR-753` - the orchestrator works in windows sized by context tokens

An orchestrator client SHALL work in windows, each owned by one person.
`mix lagrange.loop window open` and the MCP tool `window` SHALL record a
`window_opened` event with the person, a window number one above that
person's last, the context size the session reports, the fact
`handoff --check` reads (`coding-loop/FR-198`), and each repository's
runway as the watch last computed it (`coding-loop/FR-755`). `window --check` SHALL
answer `due: window` when the reported size has grown by at least `loop:
[orchestrator: [window: [tokens:]]]` (default 200000) since the open
window's opening size, or when the session reports a compaction after the
window opened, and `due: none` otherwise, each with the figures; with
`tokens: nil` it SHALL answer `due: none`. With no open window it SHALL
answer `due: window`. The gatehouse-openspec plugin's hook SHALL, in a
session that has run `brief --orchestrator`, raise the window trigger as
additional context once per window, SHALL be silent in any other
session, and SHALL never stop a tool call.

#### Scenario: context growth decides {#coding-loop/FR-753/S1}
- **GIVEN** `tokens` of 200000 and a window opened at a reported size of 30000
- **WHEN** `window --check` runs at 229999, then at 230000, then with `tokens: nil`
- **THEN** it answers `due: none`, then `due: window` with both figures, then `due: none`

#### Scenario: a compaction closes the window late {#coding-loop/FR-753/S2}
- **GIVEN** a window opened at 30000 and a session that reports a compaction after it, at a reported size of 25000
- **WHEN** `window --check` runs
- **THEN** it answers `due: window` naming the compaction

#### Scenario: the hook speaks once per window {#coding-loop/FR-753/S3}
- **GIVEN** a session with a client file and an open window past its size
- **WHEN** two tool calls finish, then a new window opens, then the size passes it again
- **THEN** the hook adds the window trigger after the first call only, and once more after the new window passes its size

### Requirement: `coding-loop/FR-754` - a window's review is computed from the store, and the next window opens with it

`window close [--note TEXT]` SHALL print, in a fixed order, the figures
of the open window from its opening time to now, for every repository the
loop database holds: landings, task commits, tasks started, parks by
cause, items decided by the orchestrator with their median age at the
decision, items waiting on the person with the oldest age, the
person's `plan` entries written in the window, done and open, the runway
each repository had at the window's open beside the hours its tasks
closed in the window took, and the turns the `Stop` hook counted asleep
(`coding-loop/FR-756`). It SHALL
record them as a `window_closed` event with the note of at most 280
characters, and SHALL open the next window as `window open` does. The
figures SHALL be a pure function of the store, the window's open time and
the close time. `brief --orchestrator` SHALL print the person's open
window (number, opening size) and the last closed window's figures in
its plan section. A caller whose `GATEHOUSE_ACTOR` is `agent` or `runner`
SHALL be refused `window open` and `window close`.

#### Scenario: the review counts what happened in the window {#coding-loop/FR-754/S1}
- **GIVEN** a window opened at T, two landings and five task commits after T and one landing before T, three `plan` entries written after T of which two are done
- **WHEN** `window close --note "gate reds held lane x"` runs
- **THEN** it prints 2 landings, 5 task commits and plans 2 done of 3, records one `window_closed` event with them and the note, and a `window_opened` event with the next number follows

#### Scenario: the brief shows the rhythm {#coding-loop/FR-754/S2}
- **GIVEN** window 4 closed and window 5 open
- **WHEN** `brief --orchestrator` runs twice with no write between
- **THEN** both bodies name window 5 open and window 4's figures, and are byte-equal

#### Scenario: an agent cannot close a window {#coding-loop/FR-754/S3}
- **WHEN** `window close` runs with `GATEHOUSE_ACTOR` `agent`
- **THEN** it is refused and no event is recorded

### Requirement: `coding-loop/FR-755` - the watch warns the orchestrator while the startable work still lasts

Each tick the watch SHALL compute, per repository, the runway: the open
tasks of its startable changes (approved, not held, not waiting on the
person, every `depends_on` landed) times the median minutes from a
task's `task_started` event to its `closed` event over the last 14 days
(30 minutes with fewer than 10 such tasks), divided by the repository's
lanes. While the runway is under `loop: [orchestrator: [runway_hours:]]`
(default 4), the inbox SHALL hold one item addressed to the orchestrator,
kind `runway`, per repository, naming the runway, the drafts awaiting
approval with their task counts, and the items waiting on the person
ordered by the open tasks their answer would make startable. Where lane
kinds are declared (`coding-loop/FR-211`), the item SHALL show the runway
per kind. A repeat SHALL update the item, not add one; the item SHALL
close itself once the runway has stayed at or above the setting for 10
minutes; `runway_hours: nil` SHALL turn it off.

#### Scenario: the item opens before the queue is empty {#coding-loop/FR-755/S1}
- **GIVEN** `runway_hours` of 4, 2 lanes, a median of 30 minutes and startable changes with 12 open tasks
- **WHEN** the watch ticks
- **THEN** the runway is 3 hours and one `runway` item names it, the drafts awaiting approval and the person items in the order of the tasks they unblock

#### Scenario: the item closes and does not repeat {#coding-loop/FR-755/S2}
- **GIVEN** an open `runway` item
- **WHEN** the watch ticks twice more under the setting, then a draft with 10 tasks is approved, and the watch ticks at once and again 10 minutes later
- **THEN** one item exists after the two ticks, it is still open at the tick after the approval, and it closes at the tick 10 minutes later

#### Scenario: a hidden empty kind shows {#coding-loop/FR-755/S3}
- **GIVEN** declared lane kinds, a feature runway of 6 hours and no startable hardening change
- **WHEN** the watch ticks
- **THEN** the item shows the hardening runway as 0 hours

### Requirement: `coding-loop/FR-756` - the orchestrator skill plans each window, reviews it, and never ends a turn asleep

The orchestrator skill SHALL state in `SKILL.md` that: at a window's open
the orchestrator writes `plan` entries for the next `runway_hours`
covering every repository it drives and each declared lane kind, each
entry naming an outcome (a landing, a started change, an answered
question) and why it matters, plans no new start that adds to a queue
past its objective (`coding-loop/FR-757`), plans hardening first in a
window marked `reliability`, names per stream what is most likely to stop it, and puts to
the person in the same turn the questions that planned work will need;
over the weekly pace the plan holds only priority 1 and 2 work; at `due: window` it runs `window close` with a note, writes a
lesson row or a draft for each miss, and opens and plans the next window
in the same turn; a `runway` item is a planning trigger handled in the
turn it arrives; and in loop mode it ends no turn without a background
`inbox --for orchestrator --wait` running. Its tool reference SHALL list
`window`, and every name it uses SHALL pass `coding-loop/FR-121`.

While `inbox --wait` runs it SHALL keep a marker holding its process id
under the git common directory, and remove it when it exits. The
gatehouse-openspec plugin SHALL add a `Stop` hook that, in a session that
has run `brief --orchestrator`, when no marker names a live process,
blocks the stop once with the instruction to start the background wait;
when the harness reports that the stop hook is already active, it SHALL
let the stop through and append one line to a count file beside the
session's client file. In any other session, or with a live marker, it
SHALL let the stop through and write nothing. Like the hand-off hook, it
starts no Elixir and always exits 0.

#### Scenario: the skill states the window cycle {#coding-loop/FR-756/S1}
- **WHEN** the skill's text is read by the skill names test
- **THEN** it names `window open`, `window --check`, `window close`, the `runway` item, the background inbox wait as the last act of a loop-mode turn, an outcome and its reason per plan entry, the queue limit, the `reliability` window, what is most likely to stop each stream, and the priority 1 and 2 limit over the weekly pace

#### Scenario: a turn that would end asleep is stopped once {#coding-loop/FR-756/S2}
- **GIVEN** a session with a client file and no live wait marker
- **WHEN** its turn stops, then stops again with the stop hook reported active
- **THEN** the first stop is blocked with the instruction to start `inbox --for orchestrator --wait` in the background, and the second is let through and adds one line to the count file

#### Scenario: a waiting or foreign session is left alone {#coding-loop/FR-756/S3}
- **GIVEN** a session with a client file and a marker naming a live `inbox --wait`, and a session with no client file
- **WHEN** each turn stops
- **THEN** both stops are let through and no count file is written

#### Scenario: the wait leaves no stale marker {#coding-loop/FR-756/S4}
- **GIVEN** `inbox --for orchestrator --wait 1` started
- **WHEN** it times out, and another run is killed while waiting
- **THEN** no marker remains after the timeout, and the killed run's marker names a dead process, so the `Stop` hook treats the session as asleep

### Requirement: `coding-loop/FR-757` - a window's review pairs throughput with its costs and holds the loop to objectives

Beside the figures of `coding-loop/FR-754`, `window close` SHALL print
for the window: the landings reverted and the hand-backs sent back,
beside the landings; the open changes, the busy lanes and the median
hours from a change's first `task_started` to its landing; the drafts
the previous window created and how many of them are now approved,
landed or withdrawn; and, for each objective of `loop: [orchestrator:
[objectives:]]`, its target, the window's figure and whether it was met.
The objectives SHALL default to `item_age_minutes: 10` (the median age of
an orchestrator item when decided) and `runway_low_minutes: 0` (the
minutes a `runway` item was open), and `objectives: []` SHALL turn them
off. When the closed window missed an objective, the window it opens
SHALL be marked `reliability`, recorded in its `window_opened` event, and
`brief --orchestrator` SHALL name the mark and the missed objective. The
figures SHALL be a pure function of the store, the window's open time and
the close time.

#### Scenario: throughput is shown with its costs {#coding-loop/FR-757/S1}
- **GIVEN** a window with three landings of which one was reverted, and one hand-back sent back
- **WHEN** `window close` runs
- **THEN** it prints 3 landings beside 1 reverted and 1 sent back, and the open changes, busy lanes and median change hours

#### Scenario: the last review's drafts are followed up {#coding-loop/FR-757/S2}
- **GIVEN** a previous window that created two drafts, one now approved
- **WHEN** the next `window close` runs
- **THEN** it prints drafts followed up 1 of 2

#### Scenario: a missed objective takes the next window {#coding-loop/FR-757/S3}
- **GIVEN** the default objectives and a window whose orchestrator items had a median age of 25 minutes when decided
- **WHEN** `window close` runs, then `brief --orchestrator`
- **THEN** the close prints `item_age_minutes` 25 of 10 not met, the next window's `window_opened` event carries `reliability`, and the brief names the mark and the objective

#### Scenario: objectives off {#coding-loop/FR-757/S4}
- **GIVEN** `objectives: []` and the same window
- **WHEN** `window close` runs
- **THEN** it prints no objective and the next window carries no mark
