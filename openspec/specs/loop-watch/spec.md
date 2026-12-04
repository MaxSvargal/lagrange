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
