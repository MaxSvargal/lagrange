## ADDED Requirements

### Requirement: `coding-loop/FR-578` - running loops that commit nothing open one health item

Each tick, for each repository it serves, the watch SHALL count the task
commits (`closed` events that carry a commit) and the coder turns with edits
of that repository's loops over the last `loop: [health: [output_minutes:]]`
minutes (default 120). When at least one loop of the repository started
before the window began and has not ended, and no task commit of the
repository falls inside the window, the watch SHALL keep one open item of
kind `no_output`, keyed by the repository and addressed to the orchestrator.
The item SHALL name each running loop with its change, the kind of its last
event and that event's age, and the window's task starts and coder turns
with edits. When it opens the item, the watch SHALL run `on_wait` once and
write one line beginning `warning:` to its standard error; a later tick
SHALL NOT open a second item, run `on_wait` again or repeat the line. The
first tick with a task commit in the window, or with no running loop of the
repository, SHALL close the item. With `output_minutes: nil` the watch SHALL
open no `no_output` item.

#### Scenario: edits that never commit open the item {#coding-loop/FR-578/S1}
- **GIVEN** a repository with one loop started 3 hours ago that has written 6 `task_started` events and 6 `turn` events with edits and no `closed` event with a commit, and `output_minutes: 120`
- **WHEN** the watch ticks twice
- **THEN** the first tick opens one `no_output` item that names the loop, its change, its last event and the counts 6 and 6, runs `on_wait` once and writes one `warning:` line, and the second tick adds no item, no `on_wait` call and no line

#### Scenario: a young loop or a recent commit opens nothing {#coding-loop/FR-578/S2}
- **GIVEN** a repository with one loop started 90 minutes ago and no task commit, and another repository whose loop started 5 hours ago and closed a task with a commit 100 minutes ago, both with `output_minutes: 120`
- **WHEN** the watch ticks
- **THEN** neither repository has a `no_output` item

#### Scenario: a commit closes the item {#coding-loop/FR-578/S3}
- **GIVEN** an open `no_output` item for a repository whose loops wait for a warm slot
- **WHEN** a loop of that repository closes a task with a commit and the watch ticks
- **THEN** the item is closed and `on_wait` is not run again

### Requirement: `coding-loop/FR-579` - status prints each repository's output

`mix lagrange.loop status` SHALL print one line beginning `output:` for each
repository the watch serves, with the task commits in the last hour, the
task commits per hour over the last `output_minutes`, the coder turns with
edits and the task starts over that window, and the age of the repository's
last task commit, or `none` when it has none. `--json` SHALL carry the same
figures under `output`.

#### Scenario: the output line {#coding-loop/FR-579/S1}
- **GIVEN** a repository whose loops closed 4 tasks with commits in the last 2 hours, 1 of them in the last hour, the last one 20 minutes ago, with 9 coder turns with edits and 5 task starts in those 2 hours, and `output_minutes: 120`
- **WHEN** `mix lagrange.loop status` runs
- **THEN** its `output:` line reads 1 task commit in the last hour, 2.0 per hour, 9 edited turns, 5 task starts and a last commit 20 minutes ago, and `--json` holds the same numbers

### Requirement: `coding-loop/FR-580` - the host channel hears a no-output item while runs are in flight

The idle-red alarm (`coding-loop/FR-356`) SHALL treat an open `no_output`
item as standing whether or not a run is in flight or the repository is
otherwise busy, and SHALL send it through the host's alert channel once when
it is first seen and then once an hour while it stays open. Every other item
SHALL keep the idle rule of `coding-loop/FR-356`.

#### Scenario: an alert while loops run {#coding-loop/FR-580/S1}
- **GIVEN** an open `no_output` item for a repository with a run in flight, and an open `stall` item of another kind for the same repository
- **WHEN** the alarm checks now and again 30 and 61 minutes later
- **THEN** the injected sender is called for the `no_output` item at the first and the third check only, and never for the other item
