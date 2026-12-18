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
