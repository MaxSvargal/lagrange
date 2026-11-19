## ADDED Requirements

### Requirement: `coding-loop/FR-524` - a red only a person can clear parks the task at once with one ask

When a check's blocking findings are all owned by a person
(`gates/FR-035`), the runner SHALL park the task before any further coder
turn, with no repair counted, and SHALL open one inbox item addressed to
the person that names the step, the finding's message with its measured
value, and the step's fix command, keyed by the change and the step so a
second park on the same step opens no second item. When a check holds
both agent-owned and person-owned findings, the coder's prompt SHALL
carry only the agent-owned ones. The watch SHALL NOT start the task again
while that item is open and neither the run's base nor the task's tree has
moved.

#### Scenario: a memory baseline red parks before a turn {#coding-loop/FR-524/S1}
- **GIVEN** a task whose start check fails only on step `registries`, a person-owned finding `registries peaked at 197 MB against its baseline of 17 MB` with fix `mix gatehouse.memory --write`
- **WHEN** the runner starts the task
- **THEN** no coder turn runs, the run is `waiting`, its repair count is 0, and one open inbox item addressed to the person names `registries`, `197 MB`, `17 MB` and `mix gatehouse.memory --write`

#### Scenario: the same red after a turn {#coding-loop/FR-524/S2}
- **GIVEN** a task whose start check passed and whose coder's turn leaves a tree that fails only on that person-owned `registries` finding
- **WHEN** the runner judges the turn
- **THEN** the task parks with the same one ask and no repair prompt is sent

#### Scenario: a second park on the same step {#coding-loop/FR-524/S3}
- **GIVEN** an open item for change C and step `registries`
- **WHEN** another task of C parks on a person-owned `registries` finding
- **THEN** C still holds exactly one open item for `registries`

#### Scenario: mixed owners {#coding-loop/FR-524/S4}
- **GIVEN** a check with one agent-owned `format` finding and one person-owned `registries` finding
- **WHEN** the runner sends the repair prompt
- **THEN** the prompt names the `format` finding and does not name `registries`

#### Scenario: the watch waits for the person {#coding-loop/FR-524/S5}
- **GIVEN** a task parked on a person-owned red with its item open, and an unmoved base and tree
- **WHEN** the watch ticks twice
- **THEN** it starts no loop for the change, and after the base moves it starts one

### Requirement: `coding-loop/FR-525` - a red the JSON lines do not name is classified before it reaches a coder

When a gate exits non-zero, ends no step `environment` and its JSON lines
name no failing step, the check SHALL take its findings from the gate's
summary line `GATE: N failed, M skipped: STEP, ...`, one agent-owned
finding per named step carrying the message the gate printed under
`STEP failed:`, or `STEP failed` when it printed none. With no summary
line, output showing a compile failure SHALL give one agent-owned finding
of step `compile` with the output's last 20 lines, and any other output
SHALL end the check as environment kind `harness`, which the runner parks
on as on any environment kind (`testing/FR-1059`), naming the log and the
output's last line. No check SHALL carry the finding "named no finding".

#### Scenario: the summary names the step {#coding-loop/FR-525/S1}
- **GIVEN** gate output whose JSON lines all say `passed`, then `registries failed:` followed by `registries peaked at 197 MB against its baseline of 17 MB`, and `precommit: 1 failed, 0 skipped: registries`, with exit 1
- **WHEN** the loop parses it
- **THEN** the check holds one finding of step `registries` whose message holds `197 MB`, and no finding of step `gate`

#### Scenario: two steps in the summary {#coding-loop/FR-525/S2}
- **GIVEN** a summary line `precommit: 1 failed, 1 skipped: credo, dialyzer` and no JSON line failing
- **WHEN** the loop parses it
- **THEN** the check holds findings of steps `credo` and `dialyzer`, each with its own message

#### Scenario: a compile failure before any step {#coding-loop/FR-525/S3}
- **GIVEN** output holding `== Compilation error in file lib/a.ex ==` and no JSON line or summary line, with exit 1
- **WHEN** the loop parses it
- **THEN** the check holds one finding of step `compile` whose message holds `lib/a.ex`

#### Scenario: anything else is a harness fault {#coding-loop/FR-525/S4}
- **GIVEN** output `** (Mix) Could not start application gatehouse` with no JSON line, summary line or compile failure, and exit 1
- **WHEN** the runner judges the check after a turn
- **THEN** the check is environment kind `harness` with no finding, the task parks `waiting` with a reason naming the log and that line, and no repair is counted

### Requirement: `coding-loop/FR-526` - a gate is not run again on a tree, base and environment that already hold its red

Each `gate_run` event (`coding-loop/FR-265`) SHALL also record the tree,
the base commit, the environment fingerprint of design D4, the outcome of
`coding-loop/FR-527` and, for a red, its findings. Before it runs a gate
for a change, the runner SHALL look up the newest `gate_run` of that
change and gate on the same tree, base commit and fingerprint, and when it
is red and did not exit 75 SHALL reuse its verdict, recording a
`check_reused` event that names the event it reused, and run no gate. A
task start whose reused red is the one its task's last run stalled on
SHALL park with one ask naming that event's log instead of starting a
coder turn.

#### Scenario: the next task after a park reuses the red {#coding-loop/FR-526/S1}
- **GIVEN** task 1.1 parked after a red check on tree T, base B and fingerprint F
- **WHEN** task 1.2 starts on T, B and F
- **THEN** the gate command is not run, a `check_reused` event names 1.1's `gate_run` event, and 1.2's first prompt holds that check's findings

#### Scenario: a turn that made no edit {#coding-loop/FR-526/S2}
- **GIVEN** a red check on tree T and a coder turn after which the tree is still T
- **WHEN** the runner judges the turn
- **THEN** the gate command is not run again, and the task stalls as `the turn moved no line`

#### Scenario: a changed environment runs the gate {#coding-loop/FR-526/S3}
- **GIVEN** a red `gate_run` on T and B under fingerprint F, and a PATH that now resolves one more executable
- **WHEN** the task starts again on T and B
- **THEN** the fingerprint differs from F and the gate runs

#### Scenario: a capped run is not reused {#coding-loop/FR-526/S4}
- **GIVEN** a `gate_run` on T, B and F that exited 75
- **WHEN** a task starts on T, B and F
- **THEN** the gate runs

#### Scenario: a restart onto the red it stalled on {#coding-loop/FR-526/S5}
- **GIVEN** task 2.1 whose last run stalled on a red `gate_run` on T, B and F
- **WHEN** a new loop starts 2.1 on T, B and F
- **THEN** no gate and no coder turn run, and the task parks with one ask naming that `gate_run`'s log

### Requirement: `coding-loop/FR-527` - the watch reports each day's gate time by outcome and the turns that made no edit

Each `gate_run` event SHALL carry one outcome: `green` for exit 0,
`capped` for exit 75, `harness` for environment kind `harness`,
`red_person` when every blocking finding is person-owned, and `red_agent`
otherwise. Once per UTC day the watch SHALL record one `gate_spend` event
for the day before, per repository, holding per outcome the count of gate
runs and their summed wall time, the count of coder turns with their wall
time, and the count of those turns that made no edit with their wall time.
`mix lagrange.loop status` SHALL print the newest `gate_spend` as one line
that gives each outcome's hours and the share of gate time that was not
green, and the share of turns that made no edit. A `gate_run` with no
outcome SHALL count by its exit: 0 as `green`, 75 as `capped`, any other
as `red_agent`.

#### Scenario: one day's figures {#coding-loop/FR-527/S1}
- **GIVEN** the day before holds `gate_run` events of 2 h `green`, 3 h `red_agent`, 1 h `red_person` and 1 h `capped`, and 4 turns of which 3 made no edit
- **WHEN** the watch's daily pass runs
- **THEN** one `gate_spend` event for that day holds those hours per outcome and turns 4, no edit 3, and `status` prints `71%` of gate time not green and `75%` of turns with no edit

#### Scenario: once per day {#coding-loop/FR-527/S2}
- **WHEN** the watch ticks twice on the same UTC day
- **THEN** one `gate_spend` event exists for the day before

#### Scenario: events from before this change {#coding-loop/FR-527/S3}
- **GIVEN** `gate_run` events with no outcome, exits 0, 1 and 75
- **WHEN** the daily pass runs
- **THEN** they count as `green`, `red_agent` and `capped`
