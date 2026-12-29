# loop-watch Specification

## Purpose
The loop's watch: what it starts, what it asks a person, how it stalls, retries and reports.

## Requirements

### Requirement: `coding-loop/FR-234` - a blocked task parks with its blocker

The coder's closing note SHALL take an optional string `blocked`, and the
coder's system prompt SHALL tell it to set `blocked` to the blocker when the
task cannot be done in this checkout. When a partial note sets a non-blank
`blocked`, the runner SHALL keep the run's diff, park the task with the ask
`blocked: task ID: TEXT`, record the overflow event with outcome `blocked`,
and SHALL NOT commit a stable part or add a subtask. A stable part SHALL NOT
consist only of the change's own `tasks.md`, and its subtask SHALL be added
directly under its task's current line. The store's atom attributes SHALL
name their closed sets so every stored value loads.

#### Scenario: a blocked note parks the task {#coding-loop/FR-234/S1}
- **GIVEN** a partial note with `blocked: "change x has not landed"` and no `rest_tokens`
- **WHEN** the task overflows
- **THEN** the run is parked with ask `blocked: task 1.1: change x has not landed`, the event outcome is `blocked`, and no stable-part commit exists

#### Scenario: progress text is no stable part {#coding-loop/FR-234/S2}
- **GIVEN** a partial note whose `stable_files` is only the change's `tasks.md`
- **WHEN** the task overflows
- **THEN** no subtask is added and no stable-part commit is made

#### Scenario: the subtask lands under its task {#coding-loop/FR-234/S3}
- **GIVEN** an earlier task of the run lengthened `tasks.md`
- **WHEN** a later task commits a stable part
- **THEN** its subtask line follows that task's own line

#### Scenario: stored atoms load {#coding-loop/FR-234/S4}
- **GIVEN** a run stored with radius `coupled` and a loop with outcome `waiting`
- **WHEN** they are read through Ash
- **THEN** they load as atoms, and every atom attribute of the store names its closed set

#### Scenario: the engine's stored atoms name their sets {#coding-loop/FR-234/S5}
- **GIVEN** the experiment's `stop_code` and a host consumption row's `unit`
- **WHEN** their attribute constraints are read
- **THEN** each lists its closed set of values

### Requirement: `coding-loop/FR-235` - the loop skips the tasks it cannot do

The task picker SHALL start no run for an open task whose text marks it
attended (`{person: ...}` or `(attended`), nor for one that names a change as
a precondition with `lands` or `has landed` while that change is still under
`openspec/changes/`. The loop SHALL record a `skipped` event with the reason
for each, go on to the next task, and `mix lagrange.loop status` SHALL list
each skipped task once with its reason. A change with a skipped task SHALL end
`waiting`, SHALL NOT be finished or landed, and SHALL hold its dependents.

#### Scenario: an attended task is skipped {#coding-loop/FR-235/S1}
- **GIVEN** tasks 1.1 `(attended, {person: machine})` and 1.2 plain
- **WHEN** the loop runs the change
- **THEN** only 1.2 gets a run, a `skipped` event names 1.1 as attended, status lists it, and the loop ends `waiting`

#### Scenario: a task after an unlanded change is skipped {#coding-loop/FR-235/S2}
- **GIVEN** task 1.1 "After `x` lands, ..." and `openspec/changes/x` exists
- **WHEN** the loop picks tasks
- **THEN** 1.1 is skipped with reason "waits for x to land"; once `x` is archived 1.1 is picked

#### Scenario: all tasks skipped ends waiting {#coding-loop/FR-235/S3}
- **GIVEN** a change whose every open task is attended
- **WHEN** the loop runs it
- **THEN** no run starts, no finish gate runs, and the outcome is `waiting`

### Requirement: `coding-loop/FR-250` - an undelivered answer waits

The loop SHALL find the program it starts for a coder turn before it
starts it, and a program it cannot find SHALL end the turn as a harness
fault that names the program, never as an agent exit. A harness fault
on the turn that carries a person's answer SHALL leave the run waiting
on its ask, with its kept diff, its session and its branch as they were
before the answer, and with the answer in the run's log. `mix
lagrange.loop answer` SHALL then exit non-zero and say that the answer
was not delivered and that the run still waits.

#### Scenario: the agent CLI is not on PATH {#coding-loop/FR-250/S1}
- **GIVEN** the agent CLI's executable is found nowhere on `PATH`
- **WHEN** a coder turn starts
- **THEN** the turn returns a harness fault naming the executable,
  and no agent exit status

#### Scenario: an answer that cannot start {#coding-loop/FR-250/S2}
- **GIVEN** a run waiting on a person with a kept diff
- **WHEN** a person answers it and the agent CLI cannot be found
- **THEN** the run still waits with the same ask, kept diff and
  session, its branch head is unchanged, its worktree is clean, the
  log holds the answer, and `answer` returns an error saying the
  answer was not delivered

#### Scenario: answering again delivers {#coding-loop/FR-250/S3}
- **GIVEN** the run of S2
- **WHEN** the person answers again with the agent CLI found
- **THEN** the coder resumes the run's session with the kept diff
  restored and the answer in its input

#### Scenario: a rewrite that cannot start {#coding-loop/FR-250/S4}
- **GIVEN** a run waiting on an overflow's ask, a stable part committed
- **WHEN** a person answers `rewrite: REASON` and the agent CLI cannot
  be found
- **THEN** the run still waits on the overflow's ask and its branch
  head is unchanged, so the stable part is not reverted

### Requirement: `coding-loop/FR-248` - an ask the picker now skips is withdrawn

The loop SHALL withdraw a waiting run whose task is open and the task
picker of `coding-loop/FR-235` now skips, at each watch tick and on
`mix lagrange.loop status` and `mix lagrange.loop inbox`. A withdrawn run
SHALL end with the ask `withdrawn: REASON`, REASON being the picker's skip
reason, SHALL leave the inbox, and SHALL be recorded as a `skipped` event
with that reason, so `status` lists it under "Skipped:". `inbox` SHALL
print one `withdrawn` line with the reason for each run it withdraws. A
waiting run whose task the picker would run SHALL stay waiting. The task
stays open in `tasks.md`, and the next loop of its change SHALL pick it
once the reason clears.

#### Scenario: an ask on an attended task is withdrawn {#coding-loop/FR-248/S1}
- **GIVEN** change `c` with tasks 1.1 `(attended, {person: machine})` and 1.2 plain, and a waiting run with an ask for each
- **WHEN** the waiting runs are checked
- **THEN** run 1.1 ends with the ask `withdrawn: attended: ...`, run 1.2 stays waiting, the inbox lists only 1.2's ask, `status` lists `c 1.1: attended` under "Skipped:", and a second check withdraws nothing

#### Scenario: an ask waiting on an unlanded change is withdrawn and picked again {#coding-loop/FR-248/S2}
- **GIVEN** task 1.1 "After `x` lands, ..." with a waiting run, and `openspec/changes/x` exists
- **WHEN** the waiting runs are checked, and later `x` is archived
- **THEN** the run ends with the ask `withdrawn: waits for x to land ...` and leaves the inbox, and after the archive the picker picks 1.1

#### Scenario: the watch's tick withdraws {#coding-loop/FR-248/S3}
- **GIVEN** an attended task with a waiting run
- **WHEN** the watch reads the base
- **THEN** the run ends withdrawn and the inbox lists no ask

### Requirement: `coding-loop/FR-272` - a loop idle with work opens one stall item and says so once

The watch SHALL treat a tick as stalled when all of these hold: nothing
started and nothing was planned; at least one change waits; no loop is live; and the last loop start, loop end or opening of
a waiting item is at least `loop: [health: [stall_minutes:]]` old
(default 30). A loop stays live while its unit is active or its owner process
answers. A unit that `systemctl` reads with a non-zero exit, or cannot
read, SHALL NOT count as alive; `coding-loop/FR-273` treats it as a
failed unit.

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

#### Scenario: an unreadable unit is not alive {#coding-loop/FR-272/S4}
- **GIVEN** a live code loop of change C owned by a unit, and a `systemctl` that exits 1 for it
- **WHEN** the watch ticks
- **THEN** the loop is `failed`, its `orphaned` event reads the result as `unavailable`, and the claim on C is released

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

### Requirement: `coding-loop/FR-286` - runs waiting on the same ask alert once

When three or more runs of a change wait on the same ask, ids and
numbers aside, the watch SHALL open one alert and SHALL place the hold
`change:<id>`. A usage-limit refusal repeated past its reset SHALL keep
one open item per change.

#### Scenario: three runs on one ask {#coding-loop/FR-286/S1}
- **GIVEN** three parked runs of change C whose asks differ only in their run ids
- **WHEN** the watch ticks twice
- **THEN** one alert names the ask and the three runs, and the hold `change:C` stands

#### Scenario: a repeated limit fault {#coding-loop/FR-286/S2}
- **GIVEN** a usage-limit refusal repeated past its reset twice for change C
- **WHEN** the loop records both
- **THEN** one open item names the fault

### Requirement: `coding-loop/FR-280` - the watch plans a change once while its plan run waits on an answer

The watch SHALL NOT start a plan run for a change that has a plan run
parked on an answer. It SHALL list the change as waiting, with a reason
that names the parked run and the command that answers it.

#### Scenario: a parked plan run {#coding-loop/FR-280/S1}
- **GIVEN** an approved change without a plan under `plan_approval: :auto` whose plan run parked
- **WHEN** the watch ticks twice
- **THEN** neither tick plans the change, and its waiting reason names the parked run

### Requirement: `coding-loop/FR-516` - the steward's hold and digest belong to the repository, not to a checkout's path

`mix lagrange.loop pause --steward` and `resume --steward` SHALL act on the
repository's name, the base name of its main working tree, whichever
checkout of the repository they run in. The steward's pass SHALL read the
hold by that name, so a pause written from one checkout stops a pass run from
another checkout of the same repository before its next action. The steward's
digest item SHALL be kept and listed by the same name, so `mix lagrange.loop
inbox` run in any checkout of the repository lists it.

#### Scenario: a pause from another checkout {#coding-loop/FR-516/S1}
- **GIVEN** two checkouts of one repository, and `pause --steward` run in the first
- **WHEN** the steward's pass runs from the second with an action queued
- **THEN** the pass takes no action and names who paused it, and `resume --steward` run in the first lets the next pass act

#### Scenario: a digest item seen from another checkout {#coding-loop/FR-516/S2}
- **GIVEN** a steward pass run from the second checkout that escalates one trigger
- **WHEN** a person lists the inbox from the first checkout
- **THEN** it lists the steward's digest item with that trigger, once

### Requirement: `coding-loop/FR-517` - a paused steward's unit does not start

The `lagrange-steward` service unit SHALL carry an `ExecCondition` that runs
the steward's check command before `ExecStart`. The check SHALL exit 0 when
the steward is not held, 1 when it is held, printing who set the hold and why,
and 255 when it cannot read the holds. The unit SHALL stay inactive, not
failed, while the steward is held.

#### Scenario: the unit names the check {#coding-loop/FR-517/S1}
- **GIVEN** the `loop_host` role rendered for a host with the steward enabled
- **WHEN** the steward's service unit is read
- **THEN** it has one `ExecCondition` line that runs the check command, before its `ExecStart`

#### Scenario: a held steward does not start {#coding-loop/FR-517/S2}
- **GIVEN** `pause --steward` run in another checkout of the repository
- **WHEN** the check command runs from the steward's checkout
- **THEN** it exits 1 and prints who paused it, and after `resume --steward` it exits 0

### Requirement: `coding-loop/FR-312` - the watch backs off an identical refusal

The watch SHALL key each refused start (a loop ended `refused` with a
`refused_start` event) by its change, its kind (`code` or `plan`), the
tree of `openspec/changes/<change>/` at the loop's base commit, and the
shape of its reasons, with ids, commit shas and numbers aside as in
`coding-loop/FR-286`. Refusals in a row with one key are identical. While
the newest loop of a change and kind is refused, the watch SHALL NOT
start that change and kind again before its backoff has passed since that
refusal: 15 minutes after the first identical refusal, doubled after each
further one, at most 4 hours. A base move that leaves the change tree the
same SHALL NOT reset the backoff. A change tree that differs from the
key's, at the commit the watch reads, SHALL let the watch start the change
on that tick, and a refusal with another reason shape SHALL start a new
count. While it holds a change, the watch SHALL list it as waiting with a
reason naming the refused run, the first line of its reason, the count of
identical refusals and the time of the next start. From the second
identical refusal the watch SHALL keep one open inbox item for the
orchestrator per change and kind, naming the reason and the count, and
SHALL close it on the first start of that change and kind that is not
refused. A refused plan run SHALL be held by this requirement and not by
`coding-loop/FR-281`.

#### Scenario: a base move does not repeat a refusal {#coding-loop/FR-312/S1}
- **GIVEN** an approved, planned fixture change whose code loop was refused at base commit A with "fails openspec validate --strict: Unknown item", and a commit B on the base that touches another change only
- **WHEN** the watch ticks at B 5 minutes after the refusal
- **THEN** the `:start` seam is not called, no `Loop` row is created, and the change waits with a reason naming the refused run, "Unknown item", the count 1 and the time 15 minutes after the refusal

#### Scenario: the backoff doubles and is capped {#coding-loop/FR-312/S2}
- **GIVEN** a change refused with one key twice, the second refusal at time T
- **WHEN** the watch ticks at T plus 29 minutes, at T plus 31 minutes, and, after six more identical refusals, 3 hours 59 minutes and 4 hours 1 minute after the last
- **THEN** it starts the change at T plus 31 minutes and at 4 hours 1 minute, and at neither earlier tick

#### Scenario: a changed change or reason starts at once {#coding-loop/FR-312/S3}
- **GIVEN** a change held 1 minute after an identical refusal
- **WHEN** a commit that edits the change's `tasks.md` lands on the base and the watch ticks, and, in a second run, the next refusal of the change gives another reason
- **THEN** the first tick starts the change, and after the other reason the count reads 1 and the backoff 15 minutes

#### Scenario: a refused plan run is retried after its backoff {#coding-loop/FR-312/S4}
- **GIVEN** an approved change without a plan under `plan_approval: :auto` whose plan run was refused, with the change text unchanged since
- **WHEN** the watch ticks 10 minutes and 16 minutes after the refusal
- **THEN** the first tick plans nothing and lists no `coding-loop/FR-281` reason for the change, and the second tick starts a plan run of it

#### Scenario: the orchestrator hears of a repeated refusal once {#coding-loop/FR-312/S5}
- **GIVEN** a change refused with one key once
- **WHEN** it is refused a second and a third time, and then a start of it is not refused
- **THEN** after the second refusal one open inbox item for the orchestrator names the change, the reason and the count 2, after the third the same item reads 3 and no second item exists, and after the start the item is closed

### Requirement: `coding-loop/FR-314` - `metrics` counts refused starts and crashed loops

`Status.health_metrics/3` SHALL count, for each UTC day and in the total
row, the `refused_start` events and the `crashed` events of the
repository, by the day each was recorded, as `refused` and `crashed`.
`mix lagrange.loop metrics` SHALL print both on each line and in its
JSON. A day with a refused start or a crashed loop SHALL NOT be
`unattended`.

#### Scenario: a day of refusals and a crash {#coding-loop/FR-314/S1}
- **GIVEN** in the repository on 2026-11-10 two `refused_start` events and one `crashed` event, none of the events `coding-loop/FR-275` reads, and one `refused_start` event of another repository
- **WHEN** `health_metrics(root, 1, ~U[2026-11-10 23:00:00Z])` runs
- **THEN** the day row has `refused` 2, `crashed` 1, `idle_hours` 0.0 and `unattended` false, and the total row has `refused` 2 and `crashed` 1

#### Scenario: the printed line names both {#coding-loop/FR-314/S2}
- **GIVEN** the store of `coding-loop/FR-314/S1` and a second day with neither
- **WHEN** `mix lagrange.loop metrics --days 2` runs, and then with `--json`
- **THEN** the line of 2026-11-10 holds `refused 2  crashed 1` and no `unattended`, the other day's line holds `refused 0  crashed 0` and `unattended`, and the JSON rows carry the same numbers

### Requirement: `coding-loop/FR-316` - a plan run never lowers a status and never plans work already planned

The watch SHALL NOT start a plan run for a change whose status is past
`approved`, for a change whose `tasks.md` holds a ticked task, or for an
approved change that already holds `tasks.md`, whether or not it has a
`design.md`; `plan: ready` SHALL NOT override a ticked task. Under
`plan_approval: :auto` the plan run of `coding-loop/FR-027` stays for an
approved change with no `tasks.md`. A plan run SHALL NOT write a status
lower than the one the change has at the run's start commit. When the
reviewer of `coding-loop/FR-027` blocks a plan of an approved change, the
run SHALL keep the status, SHALL land nothing on the base, SHALL keep the
plan on its branch `plan/<change>/<run>`, and SHALL open one question for
the person that names the branch and the reviewer's findings; this
replaces `coding-loop/FR-027`'s landing as a draft for a change that was
approved.

#### Scenario: an approved change with tasks and no design is not planned {#coding-loop/FR-316/S1}
- **GIVEN** under `plan_approval: :auto` an approved fixture change holding `proposal.md`, `specs/`, a contract and a `tasks.md` with one ticked and one open task, and no `design.md`
- **WHEN** the watch ticks three times
- **THEN** it starts no plan run of the change and creates no `Loop` row of kind `plan`

#### Scenario: a blocked plan keeps the approval {#coding-loop/FR-316/S2}
- **GIVEN** an approved change with no `tasks.md` under `plan_approval: :auto` and a reviewer that blocks the plan with one finding
- **WHEN** its plan run ends
- **THEN** the base's `.openspec.yaml` of the change still reads `status: approved`, the base head is the commit the run started from, the branch `plan/<change>/<run>` holds the plan, and one open question names that branch and the finding

#### Scenario: no status is lowered {#coding-loop/FR-316/S3}
- **GIVEN** a plan run of a change whose status at the start commit is `approved`, and a planner turn that writes `status: draft` into its `.openspec.yaml`
- **WHEN** the run lands its plan
- **THEN** the landed `.openspec.yaml` reads `status: approved`, and a `status_kept` run event names the status the turn wrote

### Requirement: `coding-loop/FR-317` - plan output reaches the base only through the landing

A plan run SHALL commit only on its own branch, and its commits SHALL
reach the base branch only through the landing of `coding-loop/FR-032`,
as one merge commit whose second parent is the run's branch. No other
code path of the watch or of a plan run SHALL commit, reset or update a
ref on the base branch.

#### Scenario: one merge per landed plan {#coding-loop/FR-317/S1}
- **GIVEN** an approved change with no `tasks.md` whose plan run the reviewer passes
- **WHEN** the run ends
- **THEN** the base moved by exactly one merge commit whose first parent is the start commit and whose second parent is the tip of `plan/<change>/<run>`, and `git log --first-parent` of the base shows no other new commit

#### Scenario: a run that does not land leaves the base alone {#coding-loop/FR-317/S2}
- **GIVEN** a plan run whose landing fails its gate
- **WHEN** the run ends
- **THEN** the base ref is the start commit and the run has a `plan_not_landed` event

### Requirement: `coding-loop/FR-319` - the watch reads a product's loop settings only with the code of the same commit

Before the watch moves its checkout onto a new base commit
(`coding-loop/FR-268`) it SHALL compare the Lagrange pin in that
commit's `mix.lock` with the pin of the code its BEAM runs. When they
differ it SHALL NOT move the checkout, SHALL NOT evaluate that commit's
`.gatehouse.exs`, and SHALL start no loop, no plan run and no staging
deploy; it SHALL keep one open inbox item for the orchestrator keyed
`pin:<branch>` naming both pins and the commit; it SHALL then move the
checkout, run `mix deps.get`, and exit with status 75 so its service
starts it on the new pin, the restart path of `coding-loop/FR-310`
(change `restart-the-watch-on-new-code`). A `deps.get` that fails SHALL
leave the checkout on the old commit, keep the item with the command's
last lines, and retry on the next tick, with no exit. Settings that the
running code cannot read SHALL be one reason in the tick and the same
inbox item, not a raise that ends the BEAM. The started watch SHALL
close the item on its first tick at the new pin.

#### Scenario: a new pin stops the watch before it reads the settings {#coding-loop/FR-319/S1}
- **GIVEN** a fixture product checkout whose BEAM runs Lagrange pin A, and a base commit that pins B and adds a `staging: [deploy: ...]` key pin A does not know
- **WHEN** the watch ticks with a `deps.get` seam that succeeds
- **THEN** no `ArgumentError` is raised, the `:start` seam is never called, one open item keyed `pin:main` names A, B and the commit, the checkout is at the new commit after the `deps.get` seam ran, and the watch exits with `{:shutdown, 75}`

#### Scenario: a failed fetch keeps the old code running {#coding-loop/FR-319/S2}
- **GIVEN** the repository of `coding-loop/FR-319/S1` and a `deps.get` seam that fails with "could not fetch"
- **WHEN** the watch ticks twice
- **THEN** the checkout stays on the old commit, the watch does not exit, the same single item holds "could not fetch", and the seam ran once per tick

#### Scenario: unreadable settings are a reason, not a crash {#coding-loop/FR-319/S3}
- **GIVEN** a checkout at the running pin whose `.gatehouse.exs` holds a `loop:` key the code rejects
- **WHEN** the watch ticks
- **THEN** the tick returns with the rejection as its one waiting reason, starts nothing, the item names the key, and the watch keeps ticking

### Requirement: `coding-loop/FR-569` - a moved mix.lock fetches the dependencies and restarts the watch

When the watch moves its checkout onto a new base commit
(`coding-loop/FR-268`) whose Lagrange pin equals the running one but
whose `mix.lock` differs from the `mix.lock` of the commit the checkout
is on, it SHALL move the checkout, run `mix deps.get`, and exit with
status 75 so its service starts it on the new dependencies, the restart
path of `coding-loop/FR-319`, without opening an inbox item. A
`deps.get` that fails SHALL leave the checkout on the old commit, start
nothing, keep one open item keyed `pin:<branch>` naming the commit and
the command's last lines, and retry on the next tick, with no exit. A
commit whose `mix.lock` equals the checkout's SHALL move the checkout
with no `deps.get` and no exit.

#### Scenario: a moved lock with no pin fetches and restarts {#coding-loop/FR-569/S1}
- **GIVEN** a fixture checkout whose `mix.lock` pins no Lagrange, and a base commit that changes one hex package's version in it
- **WHEN** the watch ticks with a `deps.get` seam that succeeds
- **THEN** the `:start` seam is never called, the checkout is at the new commit when the seam runs, no `pin:main` item is open, and the watch exits with `{:shutdown, 75}`

#### Scenario: a failed fetch of a moved lock holds the old commit {#coding-loop/FR-569/S2}
- **GIVEN** a fixture checkout at pin A, and a base commit at pin A that changes one hex package's version in `mix.lock`
- **WHEN** the watch ticks twice with a `deps.get` seam that fails with "could not fetch"
- **THEN** each tick starts nothing and leaves the checkout on the old commit, one `pin:main` item names the new commit and "could not fetch", the seam ran once per tick, and the watch does not exit

#### Scenario: an unchanged lock moves the checkout without a fetch {#coding-loop/FR-569/S3}
- **GIVEN** a fixture checkout at pin A, and a base commit that leaves `mix.lock` as it is
- **WHEN** the watch ticks
- **THEN** the checkout is at the new commit, the `deps.get` seam never ran, and no `pin:main` item is open

### Requirement: `coding-loop/FR-2143` - a failed in-progress change is retried like an approved one

The watch SHALL read the failure head of an `in-progress` change whose newest code loop ended `failed` as `coding-loop/FR-665` reads an approved change's, and SHALL retry or park it by the same rules. A loop with a `prepared` event of `status: failed` SHALL be of class `transient` (`coding-loop/FR-570`).

#### Scenario: an in-progress change whose slot failed to prepare is retried {#coding-loop/FR-2143/S1}
- **GIVEN** an in-progress change whose only loop failed after a `prepared` event with `status: failed`
- **WHEN** the watch ticks, then ticks again 11 minutes later
- **THEN** the first tick starts nothing and its wait line reads `failed (transient); retries at`, and the second starts the change

### Requirement: `coding-loop/FR-665` - a failed change is tried again a bounded number of times

When the newest code loop of an approved change ended `failed`, and was neither refused, orphaned, stopped nor a platform crash, the watch SHALL read the loop's class as `coding-loop/FR-570` does and SHALL start the change again, from that loop's branch when it exists, at most `failed_retries:` (default 2) times in a row per class. A `transient` loop SHALL start again after the backoff of `coding-loop/FR-570`. A `merits` loop SHALL start again once the base moved past the loop's commit or `failed_retry_hours:` (default 6) passed since the loop ended, whichever comes first, and SHALL keep the orchestrator item of `coding-loop/FR-570` open while it waits. Past its retries a `transient` change SHALL keep that orchestrator item, and a `merits` change SHALL keep a wait line and one person item `failed:CHANGE:LOOP` naming the failure and how to run it by hand; either SHALL start again once the base moves past the newest loop's commit (`coding-loop/FR-570`). Until a retry is due the change's wait line SHALL name when it retries.

#### Scenario: a moved base starts the failed change again {#coding-loop/FR-665/S1}
- **GIVEN** an approved change whose only loop failed on its merits, and main moved past that loop's commit
- **WHEN** the watch ticks
- **THEN** it starts the change again from the failed loop's branch

#### Scenario: the hours start it again on an unmoved base {#coding-loop/FR-665/S2}
- **GIVEN** the failed change of S1 on an unmoved base
- **WHEN** the watch ticks one hour after the failure, then seven hours after it
- **THEN** the first tick starts nothing and its wait line names when the change retries, and the second starts it

#### Scenario: retries used up ask a person once {#coding-loop/FR-665/S3}
- **GIVEN** an approved change whose two newest loops failed on their merits, with `failed_retries: 1`
- **WHEN** the watch ticks twice on the newest loop's commit, then once after main moved past it
- **THEN** the first two ticks start nothing and one `failed:` person item names the newest loop, and the third starts the change from that loop's branch

### Requirement: `coding-loop/FR-666` - each contract is parsed once, and kept while unchanged

One read of the watch or the status SHALL parse the YAML of each distinct `contract.yaml` text at most once, whatever number of dependency edges point at its change. A parsed contract SHALL be kept per account on disk, keyed by its text, so a later process does not parse an unchanged text again; a kept entry that does not read back SHALL be parsed again, and `GATEHOUSE_YAML_CACHE=off` SHALL turn the disk copy off.

#### Scenario: one parse per contract {#coding-loop/FR-666/S1}
- **GIVEN** four approved changes, three of them depending on the first
- **WHEN** the watch reads them
- **THEN** the YAML parser runs at most four times on their contracts

#### Scenario: the next process parses only what changed {#coding-loop/FR-666/S2}
- **GIVEN** the changes of S1 read once
- **WHEN** a second process reads them, and a third after one contract changed
- **THEN** the second parses none, the third one; with the kept entries corrupted a read parses all four

### Requirement: `coding-loop/FR-741` - the checkout's deps follow its lock at every tick

At each tick, before it starts a loop or a delivery, the watch SHALL
compare the sha256 of the checkout's `mix.lock` with the stamp
`deps/.lagrange-lock`, which the watch, `Lagrange.Loop.Pin` and `mix
lagrange.loop setup` write after each fetch that succeeds. On a
difference or no stamp, whatever moved the checkout, it SHALL run `mix
deps.get` once under the checkout's build lock and write the stamp.
When the fetched lock pins other Lagrange code than the watch runs, the
watch SHALL then exit 75 so its service starts it on the new pin, as
`coding-loop/FR-319` does. A fetch that fails SHALL keep one
`deps:<checkout>` item with the end of its output, `status` SHALL name
it, and the commands the watch starts SHALL run with `--no-deps-check`
until a fetch succeeds, when the item closes.

#### Scenario: a landing moved the lock {#coding-loop/FR-741/S1}
- **GIVEN** a checkout whose `mix.lock` was moved by a landing's follow, not by the watch's advance, and a stamp of the old lock
- **WHEN** the watch ticks
- **THEN** it runs the deps fetch once before any start, writes the stamp of the new lock, and the next tick fetches nothing

#### Scenario: a failed fetch is named and commands run on {#coding-loop/FR-741/S2}
- **GIVEN** a checkout whose lock differs from its stamp and a fetch that fails with `could not resolve host`
- **WHEN** the watch ticks and starts a delivery
- **THEN** one `deps:` item holds the fetch's last lines, `status` names it, the delivery's command carries `--no-deps-check`, and a later tick whose fetch succeeds closes the item

#### Scenario: a new Lagrange pin restarts the watch {#coding-loop/FR-741/S3}
- **GIVEN** a lock moved by a landing to a Lagrange pin other than the running one
- **WHEN** the watch ticks and the fetch succeeds
- **THEN** the watch exits 75 before it starts anything

### Requirement: `coding-loop/FR-742` - the watch builds the checkout once before its deliveries

When a tick finds the checkout's commit or its deps stamp changed since
the watch's last compile, the watch SHALL compile the checkout once
under its build lock before it starts deliveries, and record the commit
it built. A delivery the watch starts on a current build SHALL neither
compile the project nor take the checkout's build lock, so the
deliveries of one tick run side by side. A compile that fails SHALL be
named in `status` and the deliveries SHALL start as now, each compiling
for itself.

#### Scenario: two deliveries after a move run side by side {#coding-loop/FR-742/S1}
- **GIVEN** a checkout moved one commit and two decided asks
- **WHEN** the watch ticks
- **THEN** it compiles once, then starts both deliveries, and neither delivery's command takes the build lock or prints a wait on it

#### Scenario: an unmoved checkout is not compiled again {#coding-loop/FR-742/S2}
- **GIVEN** a checkout the watch built at its current commit
- **WHEN** the watch ticks with a decided ask
- **THEN** no compile runs and the delivery starts

### Requirement: `coding-loop/FR-653` - the watch moves a product's Lagrange pin to each new stable tag through the product's gates

At each tick, after the staging pass, the watch SHALL read the base head's
`mix.lock`. When it pins `lagrange` by git, the pin's URL holds at least one
tag `stable-*`, the newest such tag by name names a commit other than the
locked one that descends from it, no `all` hold is active, and no
`pin_bump` event of the repository names that tag, the watch SHALL cut the
branch `lagrange-pin/<tag>` from the base head in a worktree, run
`mix lagrange.upgrade <tag> --json` there, and on its exit 0 commit every
change it made with the message it wrote and land the branch through the
repository's land queue, graded by the loop's `finish_gate` and pushed as
the loop's own landings are. A failed upgrade or a landing that does not
land SHALL leave the base and its pin unchanged and open one item addressed
to the orchestrator, keyed `pin-bump:<tag>`, naming the failing step and the
last lines of its output. Each attempt SHALL record one `pin_bump` event
naming the tag and its outcome, so a tag is tried once. A lock that pins no
Lagrange, a URL with no stable tag, and a newest tag that does not descend
from the locked commit SHALL run nothing and record nothing.

#### Scenario: a new stable tag lands one pin commit {#coding-loop/FR-653/S1}
- **GIVEN** a product whose `mix.lock` pins a fixture Lagrange repository at commit A, and that repository's tag `stable-2026-11-20` on commit B, a child of A
- **WHEN** the pin bump ticks twice with an upgrade seam that writes B into `mix.lock` and a commit message, and a passing grade
- **THEN** the base's first-parent history gains one landing whose `mix.lock` pins B, one `pin_bump` event names the tag with outcome `landed`, no `pin-bump:` item is open, and the upgrade seam ran once

#### Scenario: a red upgrade step leaves the pin and opens one item {#coding-loop/FR-653/S2}
- **GIVEN** the product and the tag of S1
- **WHEN** the pin bump ticks twice with an upgrade seam that exits 1 and reports the step `precommit` failed
- **THEN** the base head is unchanged and still pins A, one item keyed `pin-bump:stable-2026-11-20` names `precommit` and the output's last lines, and the upgrade seam ran once

#### Scenario: a red finish gate leaves the pin and opens one item {#coding-loop/FR-653/S3}
- **GIVEN** the product and the tag of S1, and an upgrade seam that succeeds
- **WHEN** the pin bump ticks with a grade whose finding names the step `test`
- **THEN** the base head is unchanged, one item keyed `pin-bump:stable-2026-11-20` names `test`, and the branch `lagrange-pin/stable-2026-11-20` keeps the pin commit

#### Scenario: nothing to move runs nothing {#coding-loop/FR-653/S4}
- **GIVEN** in turn a product whose lock pins no Lagrange, one whose Lagrange holds no stable tag, one whose newest stable tag names the locked commit, and one whose newest stable tag is an ancestor of the locked commit
- **WHEN** the pin bump ticks
- **THEN** the upgrade seam never runs, no `pin_bump` event is recorded and no item is open, and a watch tick of the first returns `:off` for the pin bump

### Requirement: `coding-loop/FR-2258` - the watch checkout is on its base branch before a pin is compared, and a restart that changed no pin does not repeat

Before the watch moves its checkout or compares its pin (`coding-loop/FR-319`, `coding-loop/FR-569`, `coding-loop/FR-1940`), a checkout whose HEAD is not on its local base branch SHALL be checked out on that branch when its tracked files are clean. When they are not clean, or the checkout fails, the tick SHALL hold with the one open inbox item keyed `pin:<branch>` naming the checkout, start nothing, run no `mix deps.get` and not exit. A move onto a commit with another pin SHALL run `mix deps.get` only once the checkout's HEAD is at that commit. A pin restart SHALL record its checkout pin and running pin in the item; a restart whose two pins equal the recorded ones SHALL hold the tick with the item instead of exiting with status 75. A watch on the runtime its host row declares (`runtime:`, built in `~/.local/share/lagrange/<checkout>/src`) SHALL NOT compare that commit with the pin: it keeps starting work, no switch moves it and no `runtime-lag` item asks.

#### Scenario: a detached clean checkout goes back on its base and follows it {#coding-loop/FR-2258/S1}
- **GIVEN** a fixture product checkout whose BEAM runs Lagrange pin A, with HEAD detached at its commit and clean, and a base commit that either changes no lock or pins B
- **WHEN** the watch ticks with a `deps.get` seam that succeeds
- **THEN** HEAD is on `main` at the new commit in both cases; with no lock change the seam never ran and the watch does not exit; with pin B the seam ran at the new commit and the watch exits with `{:shutdown, 75}`

#### Scenario: a detached dirty checkout holds the tick {#coding-loop/FR-2258/S2}
- **GIVEN** the checkout of `coding-loop/FR-2258/S1` with a changed tracked file and a base commit that pins B
- **WHEN** the watch ticks twice
- **THEN** each tick holds with one waiting reason naming the checkout, starts nothing, leaves HEAD where it was, the one `pin:main` item names the checkout, the seam never ran and the watch does not exit

#### Scenario: a restart onto the same pins holds instead of exiting {#coding-loop/FR-2258/S3}
- **GIVEN** a checkout moved outside the watch onto a commit that pins B while the BEAM runs A, and a first tick that exited 75
- **WHEN** the watch, still running A, ticks again
- **THEN** the seam ran, the tick holds with a reason naming the same pins, starts nothing and does not exit, and the first tick at pin B closes the item

#### Scenario: a runtime the host declares is not held for its pin {#coding-loop/FR-2258/S4}
- **GIVEN** a watch whose `LAGRANGE_PATH` is the runtime its host row declares, running pin A, and a base commit that pins B
- **WHEN** the watch ticks twice
- **THEN** the first tick moves the checkout and restarts once, the second one holds nothing and leaves no `pin:main` item, while a watch on any other path holds as in `coding-loop/FR-2258/S3`

### Requirement: `coding-loop/FR-625` - the watch raises an `after_green_main` pin once its dependency's target moves past it

At each tick, after the base is read (`coding-loop/FR-319`), for each pin
of its repository whose raise mode in the estate is `after_green_main`, the watch
SHALL read the dependency's target of `platform/FR-317` with one fetch of
that ref. When the target is a descendant of the pinned commit and not
the pinned commit itself, no raise of that dependency runs, no open
`pin-raise:DEP` item names the target, and no lane branch for the target
exists locally or under the intake prefix, the watch SHALL start `mix
lagrange.loop raise DEP --to TARGET` in its own unit and SHALL NOT wait
for it. It SHALL start at most one raise per dependency at a time; a
target that moves while a raise runs SHALL be raised at the first tick
after that raise ends, and the targets between SHALL NOT be raised. A
target that equals the pin, is not its descendant, or failed to be read
SHALL start nothing; a failed read SHALL be one reason in the tick, and
the watch SHALL keep ticking. A repository the estate does not name, or a
pin with no raise mode, SHALL start nothing.

#### Scenario: a moved green starts one raise {#coding-loop/FR-625/S1}
- **GIVEN** a fixture checkout whose base pins commit A of a bare fixture dependency, an estate that marks that pin `after_green_main`, the dependency's `green` at G, a descendant of A, and a stub unit starter
- **WHEN** the watch ticks, and ticks again while the started raise still runs
- **THEN** the first tick starts one unit running `mix lagrange.loop raise dep --to G`, and the second tick starts none

#### Scenario: a red target is not raised again and the next one is {#coding-loop/FR-625/S2}
- **GIVEN** the checkout of S1 with an open `pin-raise:dep` item naming G and no raise running
- **WHEN** the watch ticks, `green` then moves to G2, a descendant of G, and the watch ticks again
- **THEN** the first tick starts nothing, and the second starts one raise to G2

#### Scenario: a target that moved during a raise is raised once after it {#coding-loop/FR-625/S3}
- **GIVEN** the checkout of S1 with a raise to G running, and `green` moved to G2 and then to G3
- **WHEN** the raise ends red and the watch ticks
- **THEN** one raise to G3 starts, and none to G2

#### Scenario: nothing to raise, or a failed read {#coding-loop/FR-625/S4}
- **GIVEN** the checkout of S1, once with `green` at A, once with `green` at a commit that is not a descendant of A, and once with a dependency mirror that cannot be fetched
- **WHEN** the watch ticks in each case
- **THEN** no unit starts; in the third case the tick holds one reason naming the dependency and the fetch error, and the watch keeps ticking

### Requirement: `coding-loop/FR-626` - a manual pin is reported with its lag and never raised

For a pin whose raise mode in the estate is `manual`, the watch SHALL
start no raise. `mix lagrange.loop status` SHALL print, for each pin the
estate declares for its repository whatever its mode, one line `pin DEP:
SHORT, N commits behind TARGET_REF SHORT_TARGET (MODE)`, or `pin DEP:
SHORT, at TARGET_REF (MODE)` when the pin is the target, with the state of
a running raise or the step an open `pin-raise:DEP` item names, and `--json`
SHALL hold the same fields under `pins`. N SHALL be counted from the last
fetch of the target, which the line SHALL date, and a pin whose target was
never read SHALL say so in place of N.

#### Scenario: a manual pin behind green {#coding-loop/FR-626/S1}
- **GIVEN** a fixture checkout pinning commit A of a fixture dependency whose `green` is 3 commits ahead of A, and an estate that marks the pin `manual`
- **WHEN** the watch ticks twice and `mix lagrange.loop status` runs
- **THEN** no raise unit started, and status prints `pin dep:`, A's short sha, `3 commits behind green` and `(manual)`

#### Scenario: the JSON status holds the pins {#coding-loop/FR-626/S2}
- **GIVEN** the checkout of S1 with a second pin marked `after_green_main` whose last raise failed at `precommit`
- **WHEN** `mix lagrange.loop status --json` runs
- **THEN** `pins` holds both, each with its dependency, pinned commit, target ref and commit, commits behind, mode and fetch time, and the `after_green_main` pin names the failed step `precommit`

### Requirement: `coding-loop/FR-10014` - an `after_main` pin follows its dependency's main on every move and lands on compile

The estate SHALL accept the raise mode `after_main`. For a pin whose mode is `after_main`, the target of
`platform/FR-317` and `coding-loop/FR-625` SHALL be the `main` of the dependency's mirror on every move, never its
`green`, and the watch SHALL start its raise as `coding-loop/FR-625` says. The raise lane of such a pin SHALL run the
steps `raise`, `deps.get`, `compile` and `land`, and no precommit: `land` SHALL commit the lane once with the
`Pin-Raise:` trailer and push it onto the consumer's base branch on `origin`, leased on the base commit it was cut
from, with no train, land queue, intake branch or heavy check before it; a lease that fails because the base moved
SHALL fail the step and keep the `pin-raise:DEP` item, and the next tick raises again. The consumer's own precommit,
prepush and full suite SHALL run after the landing, never before it. The watch tick that next reads the base SHALL
move the loop checkout and its services onto the raised pin and restart the watch (`coding-loop/FR-319`,
`coding-loop/FR-569`).

#### Scenario: an after_main raise lands on compile {#coding-loop/FR-10014/S1}
- **GIVEN** a fixture consumer with a bare mirror whose `main` pins commit A of a bare fixture dependency, the estate marking the pin `after_main`, the dependency's `main` at M, a descendant of A, its `green` at A, intake prefix `train/`, a stub compile that exits 0 and a stub precommit that exits 1
- **WHEN** `mix lagrange.loop raise dep` runs in the consumer
- **THEN** the consumer's mirror's `main` gained one commit whose `mix.exs` and `mix.lock` pin M with `Pin-Raise: dep A..M`, the steps are `raise`, `deps.get`, `compile` and `land`, no precommit ran, and the mirror holds no `train/` branch

#### Scenario: an after_main raise that does not compile keeps the pin {#coding-loop/FR-10014/S2}
- **GIVEN** the consumer of S1 and a stub compile that exits 1
- **WHEN** the raise runs
- **THEN** the mirror's `main` is unchanged and one `pin-raise:dep` item names M and step `compile`

#### Scenario: the watch raises an after_main pin to main, not green {#coding-loop/FR-10014/S3}
- **GIVEN** the checkout of `coding-loop/FR-625/S1` with the pin marked `after_main`, the dependency's `green` at G and `main` at M, a descendant of G
- **WHEN** the watch ticks
- **THEN** one unit starts running `mix lagrange.loop raise dep --to M`

### Requirement: `coding-loop/FR-10015` - a pin behind its target for over an hour alerts

Each pin line of `coding-loop/FR-626` SHALL say how long the pin has been behind its target, counted from the
committer time of the oldest target commit the pin lacks, as `behind for AGE`, and `--json` SHALL hold it as
`behind_s`. For a pin whose mode is not `manual` and that has been behind its target for over one hour, the watch
SHALL keep one open `pin-lag:DEP` alert item for the orchestrator naming the pin, the target, the commits behind and
the age, announced once, and SHALL close it when the pin reaches its target or is behind for an hour or less.

#### Scenario: a pin behind for two hours alerts {#coding-loop/FR-10015/S1}
- **GIVEN** the checkout of `coding-loop/FR-625/S1` whose pin A is behind `main` M by commits the oldest of which was committed two hours ago, the pin marked `after_main`
- **WHEN** the watch ticks and `mix lagrange.loop status` runs
- **THEN** one `pin-lag:dep` item is open naming A, M and `2 h`, and the status line holds `behind for 2 h`

#### Scenario: a fresh lag or a raised pin closes nothing open {#coding-loop/FR-10015/S2}
- **GIVEN** the checkout of S1, once with the oldest missing commit committed 20 minutes ago, and once with the pin raised to M after the item of S1 opened
- **WHEN** the watch ticks
- **THEN** no `pin-lag:dep` item is open in either case

### Requirement: `coding-loop/FR-589` - a slot wait reads the pool size on each try

The slot wait of `coding-loop/FR-447` SHALL read the pool's size from the
host profile again before each try to take a slot, so that a raised
`slots:` or `lanes:` lets a loop that already waits take a new slot at its
next try without a restart. A lowered size SHALL take no slot above the
new size and SHALL NOT take a slot from the loop that holds it. When the
profile cannot be read, the wait SHALL keep the last size it read and
write one line beginning `warning:` that names the profile and the error,
once per wait.

#### Scenario: a raised size admits a waiting loop {#coding-loop/FR-589/S1}
- **GIVEN** a pool of size 2 with both slots held, a loop waiting for a slot, and then the profile's `slots:` raised to 3
- **WHEN** the wait tries again
- **THEN** the loop takes slot 3 at that try, and the two holders keep their slots

#### Scenario: a lowered size takes nothing above it {#coding-loop/FR-589/S2}
- **GIVEN** a pool of size 3 with slots 1 and 3 held and the profile's `slots:` lowered to 2
- **WHEN** a loop waits for a slot and the holder of slot 3 returns it
- **THEN** the waiting loop takes slot 2, never slot 3, and the holder of slot 1 keeps its slot

#### Scenario: an unreadable profile keeps the last size {#coding-loop/FR-589/S3}
- **GIVEN** a loop waiting on a pool of size 2 and a profile file that no longer parses
- **WHEN** the wait tries three more times
- **THEN** it keeps size 2, takes no slot above it, and writes one `warning:` line naming the profile

### Requirement: `coding-loop/FR-590` - a long slot wait opens one item

A loop that has to wait for a slot SHALL record one `slot_waiting` event
when its wait starts, with the pool's directory, its size and the holder
of each slot, and one `slot_taken` event with the milliseconds it waited
when it takes one. The watch SHALL sum, per change, the slot waits since
the change's last task commit, counting a wait still open up to the tick.
When that sum is over `loop: [health: [slot_wait_minutes:]]` (default 30),
the watch SHALL keep one open item of kind `slot_wait` addressed to the
orchestrator, naming the change, the loop, the pool's size, each slot's
holder and whether that holder is live, and SHALL run `on_wait` once when
it opens it. A later tick SHALL NOT open a second item for the change. The
watch SHALL close the item on the first tick where the change holds a slot
or has no live loop. With `slot_wait_minutes: nil` it SHALL open no such
item.

#### Scenario: no item before the threshold, one after {#coding-loop/FR-590/S1}
- **GIVEN** a loop of change C that has waited 29 minutes for a slot of a full pool of size 2, and `slot_wait_minutes: 30`
- **WHEN** the watch ticks, and ticks again two minutes later
- **THEN** the first tick opens no item, the second opens one `slot_wait` item naming C, size 2 and both holders, `on_wait` runs once, and a third tick opens no second item

#### Scenario: waits add up across restarts {#coding-loop/FR-590/S2}
- **GIVEN** change C with a `slot_waiting` and `slot_taken` pair of 20 minutes, then a new wait open for 15 minutes, and no task commit of C between them
- **WHEN** the watch ticks
- **THEN** it opens one `slot_wait` item for C

#### Scenario: the item closes when a slot is taken {#coding-loop/FR-590/S3}
- **GIVEN** an open `slot_wait` item for change C
- **WHEN** C's loop records `slot_taken` and the watch ticks
- **THEN** the item is closed

### Requirement: `coding-loop/FR-591` - a silent steward opens one item

Each steward pass of `coding-loop/FR-365` and `coding-loop/FR-497`, held
or not, SHALL record one `steward_pass` event in the loop database it
writes, with its start, its end, whether it was a shadow pass, the hold
when it found one, and the count of records it made by outcome. The watch
whose host profile names the steward (`deployment/FR-441`) SHALL open one
item of kind `steward_silent`, addressed to the orchestrator, when the
steward is not held by `coding-loop/FR-516` and its last `steward_pass`
is older than `loop: [health: [steward_silent_minutes:]]` (default six
times the profile's steward period). The watch SHALL judge by the events
alone: a pass that the unit skipped, whatever made `ExecCondition` exit
non-zero, or that failed before its event counts as no pass. The item
SHALL name the time of the last pass, or `never`, the steward's unit, its
last result as `systemctl` reads it and the last
`loop: [health: [tail_lines:]]` lines of its journal, or `unavailable`
with the error. It SHALL run `on_wait` once when it opens the item, open no
second item on later ticks, and close it on the first tick that sees a
newer pass or a hold.

#### Scenario: a skipped unit opens the item {#coding-loop/FR-591/S1}
- **GIVEN** a profile that names the steward with a period of 5 minutes, no hold, a last `steward_pass` 31 minutes old, and a unit whose last result reads `condition` skipped
- **WHEN** the watch ticks, and ticks again
- **THEN** one `steward_silent` item opens naming the last pass time, the unit, its result and the journal tail, `on_wait` runs once, and the second tick opens no second item

#### Scenario: a held steward opens nothing {#coding-loop/FR-591/S2}
- **GIVEN** the same profile and events, and a hold of the repository by `coding-loop/FR-516`
- **WHEN** the watch ticks
- **THEN** no `steward_silent` item opens

#### Scenario: a pass closes the item {#coding-loop/FR-591/S3}
- **GIVEN** an open `steward_silent` item
- **WHEN** a steward pass records `steward_pass` and the watch ticks
- **THEN** the item is closed

#### Scenario: a profile without the steward opens nothing {#coding-loop/FR-591/S4}
- **GIVEN** a profile that does not name the steward and no `steward_pass` event ever
- **WHEN** the watch ticks
- **THEN** no `steward_silent` item opens

### Requirement: `coding-loop/FR-592` - a host behind its source opens one item

The watch SHALL read the converged marker of `deployment/FR-442` and the
commit its source ref points at in the source repository the marker
names. When the source ref is ahead of the marker's commit and the oldest
commit the host lacks is older than `loop: [health: [converge_hours:]]`
(default 24), it SHALL keep one open item of kind `host_behind` addressed
to the orchestrator, naming the marker's commit and time, the source
commit, the count of commits between them, the roles those commits change
(paths under the host roles' directory), and the command that converges
the host. A marker without a commit, written before `deployment/FR-442`,
SHALL count as behind since the marker file's modification time. A source
it cannot read SHALL open no item and write one `warning:` line per
change of the error. The watch SHALL run `on_wait` once when it opens the
item and close it on the first tick where the marker's commit is the
source commit or a descendant of it. With `converge_hours: nil` it SHALL
open no such item.

#### Scenario: a host eight days behind {#coding-loop/FR-592/S1}
- **GIVEN** a marker naming commit A converged 8 days ago, a source `main` at B with 40 commits after A, 3 of them under `roles/loop_host/`, and `converge_hours: 24`
- **WHEN** the watch ticks
- **THEN** one `host_behind` item opens naming A, B, 40 commits, the role `loop_host` and the converge command, and `on_wait` runs once

#### Scenario: a fresh lag opens nothing {#coding-loop/FR-592/S2}
- **GIVEN** a marker naming A and a source `main` at B whose only commit after A is 2 hours old
- **WHEN** the watch ticks
- **THEN** no `host_behind` item opens

#### Scenario: an old marker counts from its file time {#coding-loop/FR-592/S3}
- **GIVEN** a marker file holding only `loop_host`, modified 8 days ago, and a readable source
- **WHEN** the watch ticks
- **THEN** one `host_behind` item opens and says the converged commit is unknown

#### Scenario: a converge closes the item {#coding-loop/FR-592/S4}
- **GIVEN** an open `host_behind` item
- **WHEN** a converge writes a marker naming the source commit and the watch ticks
- **THEN** the item is closed

### Requirement: `coding-loop/FR-733` - a watch runs no more deliveries at once than its profile's answers

At each tick the watch SHALL start a delivery only while fewer than
the host profile's `answers` of its own deliveries are live, 4 where
the profile sets none. A delivery it does not start SHALL stay due and
start at a later tick, in the order the answers were given. The watch
SHALL count a delivery live while its unit runs, whatever its run's
state. `status` SHALL name the deliveries that wait for a share as
`N answers wait for a delivery slot`.

#### Scenario: a burst of answers runs in shares {#coding-loop/FR-733/S1}
- **GIVEN** a profile with `answers: 2` and five waiting runs whose asks were decided in one minute
- **WHEN** the watch ticks while no delivery runs, and again after one delivery ends
- **THEN** the first tick starts two deliveries, the oldest answers first, and `status` says 3 answers wait; the second tick starts one more

#### Scenario: a profile without answers runs four {#coding-loop/FR-733/S2}
- **GIVEN** a profile with no `answers` and six decided asks
- **WHEN** the watch ticks
- **THEN** four deliveries start and two stay due
