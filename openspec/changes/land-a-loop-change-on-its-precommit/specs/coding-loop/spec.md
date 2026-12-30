## ADDED Requirements

### Requirement: `coding-loop/FR-10172` - finish commands run after the landing

A finished change SHALL go from its finish gate to the reviewer
(`coding-loop/FR-019`), the archive and the landing without running the
commands `loop: [finish:]` names for its radius. Those commands SHALL run on
the change's tree once the runner records `landed` or `land_queued` for it. A
command that exits non-zero SHALL be recorded as one `finish_commands` event
whose `findings` name the command, its status and its output's tail; it SHALL
NOT start a repair, park the change or undo the landing.

#### Scenario: a red finish command after a landing {#coding-loop/FR-10172/S1}
- **GIVEN** a change whose radius's `finish:` command exits 3, and a reviewer that passes
- **WHEN** the finish runs
- **THEN** the change is archived and lands with no repair turn, and a `finish_commands` event recorded after the `landed` event names the command's output

### Requirement: `coding-loop/FR-10173` - a run unit reads the row's env file

Each unit the watch starts (a run, an answer's delivery, a pin raise) SHALL
read `~/.config/lagrange/loop.env` and then the file `LAGRANGE_LOOP_ROW_ENV`
names in the watch's environment, each as an optional `EnvironmentFile`. The
role SHALL set `LAGRANGE_LOOP_ROW_ENV` to the row's env file in the drop-in
that gives the watch unit that file (`deployment/FR-301`).

#### Scenario: a row key in a run {#coding-loop/FR-10173/S1}
- **GIVEN** a watch whose `LAGRANGE_LOOP_ROW_ENV` names a file holding `ROW_KEY="1"`
- **WHEN** it starts a run unit
- **THEN** the unit's environment holds `ROW_KEY=1`

### Requirement: `coding-loop/FR-10174` - a stop the watch made spends no resume

The watch SHALL record `harness: true` in the `orphaned` event of a loop it
ended because its key lapsed or because it stopped the loop's unit
(`coding-loop/FR-1963`). The reap of a run of that loop SHALL carry
`harness: true` in its `reaped` event. An answer of `rule:orphaned` SHALL count
against `Reap.limit/0` only beyond the run's `harness` reaps, so a run stopped
for a harness reason is resumed in the tick that reaps it however often it
was stopped, and the changes that depend on it are not held by its ask.

#### Scenario: a run the watch stopped {#coding-loop/FR-10174/S1}
- **GIVEN** an orphaned run whose `orphaned` event has `harness: true`, answered by `rule:orphaned` `Reap.limit/0` times
- **WHEN** the watch ticks
- **THEN** it delivers the rule's answer again and opens no orchestrator alert

### Requirement: `coding-loop/FR-10175` - a converged task lands at once

When a task converges in a code run that lands, and the run does not go on
with another task of the same change, the runner SHALL land the run's branch
on the base at once through the land queue, graded by the finish gate
(precommit), without a review or an archive, and record a `task_landed` event
naming the task and the merge. The change's last task SHALL land through the
finish (`coding-loop/FR-020`). A task landing that fails SHALL be recorded as a
`task_land_failed` event; it SHALL NOT change the task's outcome, and the next
landing of the branch carries the task.

#### Scenario: a later task waits {#coding-loop/FR-10175/S1}
- **GIVEN** a change whose task 1.1 converges and whose task 1.2 waits on a person
- **WHEN** the run ends
- **THEN** the base holds task 1.1's commit, a `task_landed` event names 1.1 and its merge, and the change is not archived

### Requirement: `coding-loop/FR-10240` - a landing returns a branch only on a verdict

The land queue's finish gate SHALL return a branch only on a step's verdict.
The finding of a failed step SHALL be its `gatehouse: red` lines when it has
any, else its last lines, and never a progress line (`Compiling ...`,
`Generated ... app`, `==> app`). Before the gate, the lander SHALL run
`mix format` in the lane and commit what it changed. A rebase conflict whose
files are all `openspec/changes/archive/**/tasks.md` SHALL resolve to the
base's side and the rebase SHALL go on, in the land queue and in the
runner's landing. A step whose output names a missing host helper
(`/usr/local/bin/...` or `lagrange-...`, not found) SHALL be an environment
wait that keeps the entry queued and names `mix host.converge`, not a red.
A landing whose failed gate step gave a finding of preamble lines only, or
one the verdict classes name a harness cause, SHALL be queued again at the
same head, at most twice, with a `requeued` outcome line; an explicit
enqueue of a head whose last landing failed SHALL write the same line, so
the lander takes it again (`coding-loop/FR-10394`). After the third such red
the entry and its lane SHALL stay, and one `train` item for the orchestrator
SHALL name the branch and the command that lands it.

#### Scenario: progress around a red {#coding-loop/FR-10240/S1}
- **GIVEN** a failed step whose output holds compile progress lines and one `gatehouse: red format:` line
- **WHEN** its finding is taken
- **THEN** the finding is the red line alone

#### Scenario: a missing host helper {#coding-loop/FR-10240/S2}
- **GIVEN** a failed step whose output says `/usr/local/bin/lagrange-seat-fetch: No such file or directory`
- **WHEN** its finding is taken
- **THEN** it is a wait naming the helper and `mix host.converge`

#### Scenario: an archived tasks.md conflict {#coding-loop/FR-10240/S3}
- **GIVEN** a lane and a base that both changed an archived change's `tasks.md`
- **WHEN** the land queue lands the lane
- **THEN** it lands, and the base keeps its side of that file

#### Scenario: an unformatted lane {#coding-loop/FR-10240/S4}
- **GIVEN** a lane holding an unformatted Elixir file
- **WHEN** the lander formats it
- **THEN** the lane's head holds the formatted file and the worktree is clean

### Requirement: `coding-loop/FR-10241` - the converged-to-landed ratio

`mix lagrange.loop status` SHALL show a `landing:` line with the `landed` and
`task_landed` events, the `closed` task runs and their ratio over the last six
hours, counted in the database. While the ratio is under 0.8, the watch SHALL
keep one `land_ratio` item for the orchestrator, keyed by the repository, and
close it once the ratio is 0.8 or more or no task run closed in the window.

#### Scenario: a low ratio {#coding-loop/FR-10241/S1}
- **GIVEN** five closed task runs, one `landed` and one `task_landed` event in six hours
- **WHEN** the watch ticks twice, then two more tasks land and it ticks again
- **THEN** the ratio is 0.4, one `land_ratio` item is open after the two ticks, and it is closed after the third

#### Scenario: nothing converged {#coding-loop/FR-10241/S2}
- **GIVEN** no closed task run in six hours
- **WHEN** the watch ticks
- **THEN** the ratio is n/a and no item is open

## MODIFIED Requirements

### Requirement: `coding-loop/FR-020` — the runner archives and merges a finished change

When every task of a change has converged and the reviewer's verdict is
`pass` (`coding-loop/FR-019`), the loop SHALL archive the change with
`openspec archive` and `mix gatehouse.openspec.lock --write` in one commit
on the run's branch made with `GATEHOUSE_ACTOR=runner`, and land the
branch on the base (`coding-loop/FR-032`). The commands `loop: [finish:]`
names for the change's radius run after the landing (`coding-loop/FR-10172`).
A rebase conflict, a failing gate after the rebase, or an archive that
`openspec archive` refuses SHALL go to a repair run with a fresh coder
session that holds the conflicting hunks or the findings, graded as any
task. Past `finish_repairs` (default 1) the change SHALL park with an ask
naming the files or findings, and leave the base unchanged. The loop
SHALL push only when the product's settings set `push: true`.
A repair of the finish or the landing, other than of a review finding, that
ends `failed`, `stalled` or `refused` SHALL end the run `waiting` with one
item for the orchestrator naming the branch and, once the change is
archived, the commands that land it. When the base's merge conflicts in
`openspec/specs`, the runner SHALL drop the archive commit, rebase the
change's own commits on the base and archive again, recording
`archive_redone`; when that fails, the conflict SHALL go to a repair as
before.

#### Scenario: a finished change {#coding-loop/FR-020/S1}
- **GIVEN** a change whose reviewer passed and whose base has not moved
- **WHEN** the finish runs
- **THEN** the base holds the change's commits and an archive commit, the change is under `openspec/changes/archive/`, the lock is rewritten, and nothing was pushed

#### Scenario: the base moved and conflicts {#coding-loop/FR-020/S2}
- **GIVEN** a commit on the base touching the same lines as the change
- **WHEN** the finish rebases
- **THEN** a repair run's coder receives the conflicting hunks, and when its resolution passes the gate the base gains the change's merge commit; when it does not, the change parks with an ask naming the files and the base is unchanged

#### Scenario: a finish command fails {#coding-loop/FR-020/S3}
- **GIVEN** a change and a `finish:` command for its radius that fails
- **WHEN** the finish runs
- **THEN** the change is archived and lands, no repair run starts, and the failure is a `finish_commands` event after the `landed` event
