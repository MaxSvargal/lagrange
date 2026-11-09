## ADDED Requirements

### Requirement: `coding-loop/FR-164` - a task carries a class, and the planner marks the mechanical ones

A task line MAY carry `{class: NAME}`; a task without one SHALL have the
class `default`. `mix openspec.check` SHALL report a class name that is
neither `default` nor a key of `loop: [models: [classes:]]`, and SHALL
report `{class: mechanical}` on a task whose text names a scenario id.
The planner SHALL mark a task `{class: mechanical}` when every path of
its write set (`coding-loop/FR-051`) is under `docs/`, `ops/baselines/`
or a settings file, or the task carries `{no-behavior: gate runs`, and
SHALL leave every other task unmarked.

#### Scenario: an unmarked task is default {#coding-loop/FR-164/S1}
- **GIVEN** a change whose task 1.1 has no class marker
- **WHEN** the runner reads its tasks
- **THEN** task 1.1's class is `default`

#### Scenario: an unknown class {#coding-loop/FR-164/S2}
- **GIVEN** settings with `classes: [mechanical: ...]` and a task marked `{class: trivial}`
- **WHEN** `mix openspec.check` runs
- **THEN** it reports the task naming `trivial` and the known classes `default` and `mechanical`

#### Scenario: a behaviour task cannot be mechanical {#coding-loop/FR-164/S3}
- **GIVEN** a task marked `{class: mechanical}` whose text names `coding-loop/FR-164/S1`
- **WHEN** `mix openspec.check` runs
- **THEN** it reports the task naming the scenario id

#### Scenario: the planner marks {#coding-loop/FR-164/S4}
- **GIVEN** a planned change with a task whose write set is `docs/agents/gates.md`, a closing gate task, and a task that writes a test file
- **WHEN** the planner writes `tasks.md`
- **THEN** the first two carry `{class: mechanical}` and the third carries no class

### Requirement: `coding-loop/FR-165` - a class entry picks the coder's model and effort within its radii

`loop: [models: [classes: [NAME: [model:, effort:, radii:]]]]` SHALL
name a coder model and effort for a class; `radii:` SHALL default to
`[:contained, :coupled]` and SHALL NOT hold `:critical`. A coder session
SHALL run on its class's entry when the class has one and its change's
blast radius is in the entry's `radii:`, and on the entry of
`coding-loop/FR-022` otherwise. A batch (`coding-loop/FR-051`) SHALL hold
tasks of one class only. Config load SHALL refuse settings in which a
class's model equals the reviewer's model for any radius in its
`radii:`, or names a model `coding-loop/FR-022` does not. When a task's
check has failed twice on its class entry, its next repair SHALL run on
the entry of `coding-loop/FR-022` for its radius, recorded as a run
event `class_escalated` with the task, the class and both models.

#### Scenario: a mechanical task on its class entry {#coding-loop/FR-165/S1}
- **GIVEN** `models: [coder: [contained: M2, coupled: M2, critical: M3], reviewer: M3, classes: [mechanical: [model: M1, effort: :low]]]` and a `coupled` change with one `mechanical` task and one `default` task
- **WHEN** the loop runs the change
- **THEN** the mechanical task's coder session runs on M1 at low effort, the default task's on M2, and they run in two sessions

#### Scenario: critical ignores the class {#coding-loop/FR-165/S2}
- **GIVEN** the settings of S1 and a `critical` change with a `mechanical` task
- **WHEN** the loop runs it
- **THEN** the task's coder session runs on M3

#### Scenario: a class on the reviewer's model {#coding-loop/FR-165/S3}
- **GIVEN** the settings of S1 with `classes: [mechanical: [model: M3]]`
- **WHEN** the loop loads its settings
- **THEN** it refuses naming `classes: mechanical` and the reviewer, and no turn ran

#### Scenario: two failed checks escalate {#coding-loop/FR-165/S4}
- **GIVEN** the settings of S1 and a mechanical task in a `coupled` change whose check fails twice on M1
- **WHEN** the runner starts the next repair
- **THEN** that repair runs on M2, and the run log holds a `class_escalated` event naming the task, `mechanical`, M1 and M2

### Requirement: `coding-loop/FR-166` - `status` shows each class's cost and outcome and names a class that does not pay

`mix lagrange.loop status` SHALL show, per class with at least one
closed task among the last 20 closed tasks of that class on the
machine: the closed tasks, the cost per closed task, the share whose
first check passed, the repair rounds per task, and the escalations of
`coding-loop/FR-165`. When a class other than `default` has at least
five closed tasks and either costs more per closed task than `default`
or has a first-pass share more than 10 points below `default`'s,
`status` SHALL name the rule "class NAME does not pay" with both
figures. `status --json` SHALL hold the same figures under `classes`.

#### Scenario: figures per class {#coding-loop/FR-166/S1}
- **GIVEN** a run log with six closed `mechanical` tasks costing 0.10 each, all first-pass, and six closed `default` tasks costing 0.50 each, four first-pass
- **WHEN** `mix lagrange.loop status --json` runs
- **THEN** `classes.mechanical` shows 6 tasks, 0.10 per task and a first-pass share of 100, and `classes.default` 0.50 and 67, and no "does not pay" rule is named

#### Scenario: a class that does not pay {#coding-loop/FR-166/S2}
- **GIVEN** a run log with five closed `mechanical` tasks, one first-pass, three escalated, and five `default` tasks, four first-pass
- **WHEN** `mix lagrange.loop status` runs
- **THEN** it names "class mechanical does not pay" with the first-pass shares 20 and 80

#### Scenario: too few tasks to judge {#coding-loop/FR-166/S3}
- **GIVEN** a run log with four closed `mechanical` tasks, none first-pass
- **WHEN** `mix lagrange.loop status` runs
- **THEN** it shows the class's figures and names no rule for it

### Requirement: `coding-loop/FR-167` - a lane starts on its class's model and records what it ran on

`mix gatehouse.lane.new NAME --change CHANGE` (`testing/FR-1109`) SHALL
print, for the tasks of CHANGE, the model and effort `coding-loop/FR-165` picks for each
class among them, in one line per class. The orchestrator skill's lane
reference SHALL direct the orchestrator to start a lane's agent on the
printed model and effort, and to start separate lanes for tasks of
different classes. The lane report (`coding-loop/FR-153`) SHALL record,
per ticked task, its class and the model and effort the lane ran on, read
from `.gatehouse/lane.json` in the lane's git directory, which `lane.new`
writes.

#### Scenario: the start prints the entry {#coding-loop/FR-167/S1}
- **GIVEN** the settings of `coding-loop/FR-165/S1` and a `coupled` change whose lane holds one `mechanical` and one `default` task
- **WHEN** `mix gatehouse.lane.new L --change CHANGE` runs
- **THEN** it prints `mechanical: M1 low` and `default: M2` with the default effort

#### Scenario: the report records it {#coding-loop/FR-167/S2}
- **GIVEN** a lane started for one `mechanical` task on M1 at low effort, which the lane ticked, and a later settings edit that moves the class to M2
- **WHEN** `mix gatehouse.lane.report --json` runs
- **THEN** the task's entry holds class `mechanical`, model M1 and effort low

#### Scenario: the reference says so {#coding-loop/FR-167/S3}
- **GIVEN** the shipped `lagrange-orchestrator/references/lanes.md`
- **WHEN** the plugin test runs
- **THEN** it names `mix gatehouse.lane.new`'s model line as the lane's model and directs one lane per class
