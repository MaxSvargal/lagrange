## ADDED Requirements

### Requirement: `coding-loop/FR-172` - the loop measures each provider and model per blast radius and task class

An arm SHALL be the pair of a session's provider kind (`claude_cli`,
`codex_cli`, `cursor_cli` or `api`) and its model. A task's class SHALL be
computed before its session starts, from the task's line and its change
alone, by the module `loop: [route: [classes:]]` names; the default
SHALL give `no_behaviour` to a line that carries `{no-behavior:`,
`behaviour` to a line that names a scenario id, and `other` to the rest.
A cell SHALL be a role, a blast radius and a task class. A task SHALL be
finished for measurement once its change has landed (`coding-loop/FR-032`),
the task has parked, or its change was abandoned. For each cell and arm,
over the last `route: [window:]` (default 30) finished tasks of that cell
on that arm, the loop SHALL compute from run events alone: the tasks;
the first-pass check rate as `coding-loop/FR-034` defines it; repairs
per task; reviewer rejections per task, each blocking finding of the
reviewer (`coding-loop/FR-019`) counted against the arm whose session
last committed the finding's file, and a finding with no file split
over the change's arms by their task counts; tokens and turns per
ticked task; the accepted tasks, ticked tasks whose change landed; and
the cost per accepted task, the arm's whole spend on the window's tasks,
parked tasks and repairs after a reviewer's finding included, divided by
its accepted tasks, with no accepted task giving no cost. The spend
SHALL be in weighted tokens (`coding-loop/FR-060`) for every provider
kind, and the table SHALL name the unit; an arm of kind `api` SHALL
also show its spend in dollars beside it, which the choice SHALL NOT
read. An arm whose window holds a turn with usage `:not_reported` SHALL
have no cost. An arm SHALL be measured in a cell when its window holds
at least `route: [min_sample:]` (default 8) finished tasks.

#### Scenario: cost counts the work the reviewer sent back {#coding-loop/FR-172/S1}
- **GIVEN** a cell where arm A finished 10 tasks, all ticked and landed, spending 20 units, and the reviewer's two blocking findings on A's files cost A 10 more units of repair
- **WHEN** the loop computes the table
- **THEN** A has 10 accepted tasks, 0.2 reviewer rejections per task and a cost of 3.0 per accepted task

#### Scenario: a parked task costs and is not accepted {#coding-loop/FR-172/S2}
- **GIVEN** arm B finished 8 tasks in a cell, of which 6 landed and 2 parked, spending 18 units in all
- **WHEN** the loop computes the table
- **THEN** B is measured with 6 accepted tasks and a cost of 3.0 per accepted task

#### Scenario: a task still in review is not counted {#coding-loop/FR-172/S3}
- **GIVEN** a ticked task whose change waits for the reviewer
- **WHEN** the loop computes the table
- **THEN** the task is in no window until its change lands, parks or is abandoned

#### Scenario: one unit for every kind, dollars beside for api {#coding-loop/FR-172/S4}
- **GIVEN** a cell with arm A of kind `claude_cli` on a calibrated provider and arm C of kind `api`
- **WHEN** the loop computes the table
- **THEN** both arms' costs are in weighted tokens and the table names that unit, C also shows its dollars, and A shows none

### Requirement: `coding-loop/FR-173` - a session starts on the arm with the lowest measured cost, within placement

When `loop: [route: [enabled:]]` is true (the default), at each coder
or planner session start the loop SHALL choose the session's arm, with
no model call, from the eligible arms: those the placement rules allow
for the role and radius, in their order, less an arm with no capacity
now, an arm whose model equals the radius's reviewer or fallback model
(`coding-loop/FR-022`), and, for a `contained` or `coupled` change, an
arm whose provider's week is over pace (`coding-loop/FR-062`) while
another arm is eligible. The choice SHALL be, in order: on every start
of a cell that brings its starts since the last exploration to the
ceiling of one over `route: [explore_share:]` (default 0.1), unless the
radius is `critical` or the share is 0, the eligible arm with the
fewest finished tasks in the cell, ties by placement order; otherwise,
among eligible arms measured in the cell (`coding-loop/FR-172`), the
cell's preferred arm, which SHALL change to another measured arm only
when that arm's cost per accepted task is lower than the preferred
arm's by more than `route: [margin:]` (default 0.10) of it, or when the
preferred arm is not eligible, then to the cheapest; otherwise the
first eligible arm. A session SHALL keep its arm to its last turn. Each
choice SHALL be a run event naming the cell, each eligible arm with its
samples and cost, the step that decided (`explore`, `measured` or
`placement`) and the arm, and replaying the run events up to a start
SHALL give the same choice. While routing is on, the controller
(`coding-loop/FR-065`) SHALL NOT step the model of a routed role, and
`coding-loop/FR-063`'s cheaper-model step SHALL be skipped for it.

#### Scenario: the cheaper measured arm takes the start {#coding-loop/FR-173/S1}
- **GIVEN** a cell where A costs 3.0 and B 2.0 per accepted task, both measured, A preferred, and the next start is not an exploration
- **WHEN** a session of that cell starts
- **THEN** it runs on B, B becomes preferred, and the run event names both arms with their samples and costs and the step `measured`

#### Scenario: inside the margin the preferred arm stays {#coding-loop/FR-173/S2}
- **GIVEN** A preferred at 2.0 and B measured at 1.9
- **WHEN** a session starts, and later B's cost falls to 1.7 and another starts
- **THEN** the first runs on A, and the second on B

#### Scenario: an unmeasured arm is explored, not preferred {#coding-loop/FR-173/S3}
- **GIVEN** A measured, B with 3 finished tasks in a `coupled` cell, and `explore_share: 0.1`
- **WHEN** ten sessions of the cell start
- **THEN** nine run on A and the tenth on B with the step `explore`

#### Scenario: a critical change never explores {#coding-loop/FR-173/S4}
- **GIVEN** the arms of S3 in a `critical` cell
- **WHEN** ten sessions of the cell start
- **THEN** all ten run on A

#### Scenario: an over-pace provider steps aside {#coding-loop/FR-173/S5}
- **GIVEN** B preferred in a `contained` cell, B's provider over pace, and A eligible
- **WHEN** a session starts, and later one starts with A out of capacity
- **THEN** the first runs on A, and the second on B

#### Scenario: the choice replays {#coding-loop/FR-173/S6}
- **GIVEN** the recorded run events of a day with 40 session starts across three cells
- **WHEN** the choices are recomputed from the events before each start
- **THEN** every recomputed arm equals the recorded one

#### Scenario: the controller leaves a routed model alone {#coding-loop/FR-173/S7}
- **GIVEN** routing on, an over-pace week, lanes at their minimum and `tune: [tiers: [contained: [M0, M1]]]`
- **WHEN** the controller decides
- **THEN** it takes no model step, and the run event names routing as the reason

### Requirement: `coding-loop/FR-174` - `status` shows the routing table

`status` SHALL show, per cell with a finished task, one row per arm:
tasks, accepted tasks, first-pass check rate, repairs per task,
reviewer rejections per task, tokens and turns per ticked task, cost
per accepted task and its unit, dollars for an `api` arm, whether the
arm is measured, the
preferred arm, and the starts left before the cell's next exploration.
`metrics --json` and its MCP tool SHALL carry the same table, computed
by the function `metrics` uses (`coding-loop/FR-069`), so a choice's
run event SHALL name the figures the table gives for that moment. A
figure from turns that reported no usage SHALL be marked incomplete.

#### Scenario: two arms in one cell {#coding-loop/FR-174/S1}
- **GIVEN** the cell of `coding-loop/FR-173/S1`
- **WHEN** a person runs `status`
- **THEN** it shows one row for A and one for B with every figure above, B marked preferred, and the starts left before the next exploration

#### Scenario: the chat reads the same table {#coding-loop/FR-174/S2}
- **WHEN** a chat calls the `metrics` tool
- **THEN** its routing table equals the one `metrics --json` prints, and each figure a choice's run event names equals the table's at that time
