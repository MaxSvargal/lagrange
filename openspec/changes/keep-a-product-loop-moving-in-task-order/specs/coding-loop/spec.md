## ADDED Requirements

### Requirement: `coding-loop/FR-528` - a dependency match reads other tasks' numbers in the whole ask

The dependency match of `coding-loop/FR-466` and the backlog pass of
`coding-loop/FR-467` SHALL read the task numbers of a park's ask and of its
note's `blocked` text after removing the prefix `blocked: task ID:` the
runner writes, and SHALL NOT count the parked task's own id. A park, or a
waiting run in the backlog pass, SHALL be a dependency wait when that text
names by number one or more tasks of the same change that are predecessors
of the parked task under `coding-loop/FR-465` and have not converged,
whatever words and language surround the numbers; the backlog pass SHALL
NOT require the ask to begin with `blocked: task ID` or `blocked on an
undone task`. A task named this way that is not a predecessor, or has
converged, SHALL NOT make the park a dependency wait. A dependency wait
SHALL be queued after each predecessor it names. A run withdrawn as a
dependency wait SHALL NOT start again, and the inbox SHALL hold no open
`ask` or `raised` item for its task, until each task it named has
converged; the withdrawal SHALL close the run's open `ask` and `raised`
items.

#### Scenario: the task's own id is not a dependency {#coding-loop/FR-528/S1}
- **GIVEN** tasks 1.1 converged and 2.1 open with no marker, and 2.1's turn parks with the ask `blocked: task 2.1: Nothing has been run. MIX_ENV=test mix compile ran for more than 10 minutes` naming no other task
- **WHEN** the turn ends
- **THEN** the park's `verdict` event carries no `cause: dependency`, and 2.1 waits with its ask in the inbox

#### Scenario: the 2026-11-16 backlog is withdrawn {#coding-loop/FR-528/S2}
- **GIVEN** a change whose 1.1 is stalled and whose runs of 2.2, 2.4 and 4.2 wait with the asks `blocked: task 2.2: Tasks 1.1 and 2.1 must land first`, `blocked: task 2.4: Task 2.4 depends on tasks that have not landed, 1.1 first` and `blocked: task 4.2: I can't do task 4.2 in this checkout because tasks 1.1 and 4.1 haven't landed`, each with an open `ask` and `raised` item
- **WHEN** the watch first ticks
- **THEN** each run ends with an ask beginning `withdrawn: queued after`, `status` lists `4.2: queued after 1.1, 4.1`, every one of those `ask` and `raised` items is closed, and no run of 2.2, 2.4 or 4.2 starts

#### Scenario: a later task's number is not a dependency {#coding-loop/FR-528/S3}
- **GIVEN** open tasks 2.2 and 3.1 with no marker, and 2.2's turn parks with `blocked: task 2.2: the helper 3.1 adds would make this simpler`
- **WHEN** the turn ends
- **THEN** the park carries no `cause: dependency`, and 2.2 waits with its ask in the inbox

#### Scenario: no retry before every named task converged {#coding-loop/FR-528/S4}
- **GIVEN** task 4.2 withdrawn as queued after 1.1 and 4.1, and 1.1 converging in a loop that ends before 4.1 runs
- **WHEN** the watch ticks, then 4.1 converges, then the watch ticks again
- **THEN** no run of 4.2 starts after the first tick and exactly one starts after the second

### Requirement: `coding-loop/FR-529` - a run's tree is compiled before each task's first turn

Before the first coder turn of each task the runner SHALL leave the run's
worktree compiled at its `HEAD`. After the worktree is created or taken
(`coding-loop/FR-447`), and after each base merge (`base_merged`) or
restore of a kept diff that changed a tracked file, the runner SHALL run
the preparation's compile itself, outside any coder turn: `mix deps.get`
first when `mix.lock` changed, then `MIX_ENV=test mix compile`, with a
deadline of `loop: [prepare_minutes:]` (default 45) and no limit of the
coder's tools. Each such compile SHALL record a `prepared` event of
`coding-loop/FR-451` whose `source` is `base_merge`, or the take's source
after a create or take. A merge or restore that changed no tracked file
SHALL run no compile. A compile that fails or reaches its deadline SHALL
park the task with the cause `machine` of `coding-loop/FR-442`, an ask
naming the step and its log, and no coder turn. The coder's first prompt
of a task SHALL state that the tree is compiled at `HEAD` under
`MIX_ENV=test`.

#### Scenario: a base merge compiles before the turn {#coding-loop/FR-529/S1}
- **GIVEN** a run worktree and a base that moved with a change to `mix.lock` and to one source file, and a `mix` stub that records its arguments and environment
- **WHEN** the runner starts the next task
- **THEN** the stub ran `deps.get` and then `compile` with `MIX_ENV=test` before the agent's first turn call, and one `prepared` event with `source: base_merge` precedes that task's first `turn` event

#### Scenario: a merge that changes nothing compiles nothing {#coding-loop/FR-529/S2}
- **GIVEN** a run worktree whose `HEAD` already holds the base
- **WHEN** the runner starts the next task
- **THEN** the stub ran no `compile` and no `prepared` event is recorded for that task

#### Scenario: a compile over its deadline parks on the machine {#coding-loop/FR-529/S3}
- **GIVEN** `prepare_minutes: 1` and a `mix` stub whose `compile` does not end within the deadline after a base merge
- **WHEN** the runner starts the next task
- **THEN** the task parks with `cause: machine`, its ask names `compile` and a log path, the agent was never called, and the stub's process is gone

#### Scenario: the first prompt states the compiled tree {#coding-loop/FR-529/S4}
- **GIVEN** a new run worktree prepared without error
- **WHEN** the first coder turn of its first task starts
- **THEN** a `prepared` event precedes the first `turn` event, and the prompt holds the sentence that the tree is compiled at `HEAD` under `MIX_ENV=test`

### Requirement: `coding-loop/FR-530` - a product loop that converged no task for hours raises one held ask

At each tick the watch SHALL read the time since a task of its repository
last converged (its last `verdict` event `converged`, else the watch's
first start). When that time is at least `loop: [health:
[progress_hours:]]` (default 2) and the repository holds an approved
change with an open task, the watch SHALL keep one open item of kind
`no_progress` addressed to the orchestrator and keyed by the repository,
whether or not loops of the repository are live. The item SHALL be held:
a tick that finds it closed while no task of the repository has converged
since it opened SHALL reopen it. Its question SHALL begin `no task
converged in H hours:` with H the whole hours, followed by the first cause
class that holds and its evidence:

- `same_task`, when every waiting run of the repository is queued after,
  or parked behind, one task: naming the change, the task and the number
  of runs;
- `parked`, when more than half of the repository's runs that ended in
  that time ended parked or failed: naming the park cause
  (`coding-loop/FR-442`) with the most of those runs, and its count;
- `red_gate`, when the base is red (`coding-loop/FR-274`) or the last three
  gate runs of the repository are red: naming the gate and its log;
- `no_slot`, when more than half of the watch's waiting reasons for the
  repository in that time were the machine's limit of loops at once:
  naming the limit, the run units on the host and how many of them are the
  repository's;
- `refused`, when every code start of the repository in that time was
  refused: naming the most frequent reason;
- else `other`: naming the three most frequent waiting reasons.

A later tick SHALL revise the item in place when its class or evidence
changes and SHALL open no second one. The watch SHALL run `on_wait` once
when it opens the item. The first tick after a task of the repository
converged SHALL close it. With `progress_hours: nil` the watch SHALL open
no `no_progress` item. While the item is open the health pass SHALL keep
one alert keyed `stall:REPO` with the item's question, raised once when
the item opens and resolved when it closes.

#### Scenario: the RESHER week names one task {#coding-loop/FR-530/S1}
- **GIVEN** a repository whose last converged task is 7 hours old, an approved change `c` whose 1.1 stalled, and 11 waiting runs of `c` all queued after 1.1
- **WHEN** the watch ticks
- **THEN** one `no_progress` item for the orchestrator reads `no task converged in 7 hours: same_task c 1.1 (11 runs)`, and `on_wait` ran once

#### Scenario: a full host names the slots {#coding-loop/FR-530/S2}
- **GIVEN** a repository with no converged task for 6 hours and no waiting run, a limit of 12, 12 run units on the host none of which is the repository's, and the watch's waiting reasons for it all "the machine's limit of 12 loops at once"
- **WHEN** the watch ticks
- **THEN** the item's class is `no_slot`, naming the limit 12, 12 run units and 0 of the repository's

#### Scenario: under the threshold nothing opens {#coding-loop/FR-530/S3}
- **GIVEN** the repository of S1 with its last converged task 1 hour and 59 minutes old
- **WHEN** the watch ticks
- **THEN** no `no_progress` item is open

#### Scenario: the item is held until a task converges {#coding-loop/FR-530/S4}
- **GIVEN** the open item of S1
- **WHEN** a person closes it and the watch ticks with no task converged, then a task of the repository converges and the watch ticks
- **THEN** the first tick reopens it as the one open `no_progress` item of the repository, and the second closes it

#### Scenario: a live loop does not hide it {#coding-loop/FR-530/S5}
- **GIVEN** one live loop of the repository whose unit `systemctl` reads as `active`, running a gate, and no converged task for 6 hours
- **WHEN** the watch ticks
- **THEN** a `no_progress` item is open

#### Scenario: harness parks stall the loop for two hours {#coding-loop/FR-530/S6}
- **GIVEN** a repository whose last converged task is 2 hours and 10 minutes old, approved changes `a` and `b` with open tasks, and 12 runs ended in that time: 9 parked with cause `harness`, 2 parked with cause `own` and 1 failed on a crash, no waiting run queued behind one task
- **WHEN** the watch ticks, and ticks again
- **THEN** one `no_progress` item reads `no task converged in 2 hours: parked harness (9 runs)`, the health pass holds one `stall:` alert for the repository with the same text, and the second tick raises no second item or alert

### Requirement: `coding-loop/FR-531` - a waiting later task does not hold an earlier task of its change

This narrows `coding-loop/FR-363`. A waiting run SHALL hold only its own
task and the tasks that build on it under `coding-loop/FR-465`, not the
whole change. `Lagrange.Loop.Runner` SHALL run the picked tasks of a change
in `tasks.md` order and SHALL start with the earliest unticked task that has
no waiting run of its own. A task whose last run stalled, or whose ask was
answered, has no waiting run, so it SHALL be picked before every later task
of the change. A later task's park that names an earlier task as its cause
SHALL NOT hold that earlier task. When the earliest unticked task of a
change has no waiting run, a loop SHALL NOT end `waiting` on that change
before it ran a turn on that task in this loop; a loop that holds the
change for another reason SHALL name that reason in its `held` event. The
`held` event of a task SHALL name the task it holds and the run it waits
on, so one held later task is not read as the whole change.

#### Scenario: an answered 1.1 runs before the held later tasks {#coding-loop/FR-531/S1}

- **GIVEN** a change whose tasks 1.1 to 4.3 are unticked, whose 1.1 run stalled after its ask was answered, and whose 2.1 to 4.3 runs wait on asks that each say 1.1 has not landed, as loop `8c6f3cf9` of 2026-11-18 shows in design.md, Evidence
- **WHEN** the watch starts a loop on the change
- **THEN** the loop runs a turn on 1.1 first, records `held` for 2.1 to 4.3 each naming its own run, and does not end with `held ... waits on` 2.1's run before 1.1 ran

#### Scenario: a waiting later task holds only what builds on it {#coding-loop/FR-531/S2}

- **GIVEN** a change with tasks 1.1, 1.2, 2.1 and 2.2, where 2.1 has a waiting run, the others have none, 2.1's predecessor is 1.2 and 2.2's is 2.1
- **WHEN** a loop picks the change
- **THEN** 1.1 and 1.2 run in order, 2.1 is held on its waiting run, and 2.2 is held naming 2.1

#### Scenario: a converged predecessor lets the held task go {#coding-loop/FR-531/S3}

- **GIVEN** the loop of S2, whose 1.2 converges in this loop, and 2.1's ask was answered
- **WHEN** the loop reaches 2.1
- **THEN** 2.1 runs in the same loop, after 1.2

#### Scenario: every task waiting still holds the change {#coding-loop/FR-531/S4}

- **GIVEN** a change whose every unticked task has a waiting run
- **WHEN** a loop picks the change
- **THEN** no session starts on it, the loop ends `waiting`, and the `held` event names the earliest task and its run
