## ADDED Requirements

### Requirement: `coding-loop/FR-060` - the runner keeps a weekly ledger of tokens per model

The runner SHALL record each agent turn's input, cache-creation,
cache-read and output tokens per model, read from the `result` event's
per-model usage when the CLI reports it and otherwise attributed to the
session's model, into a ledger of the machine keyed by week and model.
Each row SHALL also hold weighted tokens: the sum of each class times its
weight in `loop: [budget: [weights:]]` (default `input: 1.0,
cache_creation: 1.25, cache_read: 0.1, output: 5.0`). A week SHALL run
from one weekly reset to the next: the reset time the CLI last reported
with a plan-usage share, carried forward by seven days, and otherwise
Monday 00:00 UTC. A week with a turn that reported no usage SHALL be
marked incomplete wherever its figures are shown.

#### Scenario: one turn weighted {#coding-loop/FR-060/S1}
- **GIVEN** default weights and a turn on model M1 reporting 1000 input, 2000 cache-creation, 100000 cache-read and 3000 output tokens
- **WHEN** the turn ends
- **THEN** the week's ledger row for M1 holds those four counts and 28500 weighted tokens

#### Scenario: a turn that used two models {#coding-loop/FR-060/S2}
- **GIVEN** a coder session on M1 whose `result` event reports per-model usage for M1 and M2
- **WHEN** the turn ends
- **THEN** the week's ledger holds one row for M1 and one for M2, each with its own counts

#### Scenario: a turn across the reset {#coding-loop/FR-060/S3}
- **GIVEN** the CLI last reported a weekly reset at Monday 10:00
- **WHEN** one turn ends at Monday 09:59 and another at Monday 10:01
- **THEN** the first counts in the week that ends at 10:00 and the second in the week that starts there

#### Scenario: a turn with no usage {#coding-loop/FR-060/S4}
- **WHEN** a turn ends whose `result` event reports no usage
- **THEN** `metrics` and `status` mark that week's figures incomplete

### Requirement: `coding-loop/FR-061` - the weekly allowance is calibrated from data or set by a person

`loop: [plan:]` SHALL name the subscription plan, `:max_5x` or
`:max_20x`. The loop SHALL hold, per model, the weighted tokens that use
one percent of the plan's weekly allowance, from the first source that
gives one: `budget: [weekly_tokens: [MODEL: N]]`, N weighted tokens of
that model using the whole allowance on the configured plan; a fit over
the plan-usage share readings the agent CLI reported in the last four
weeks, each the share and reset carried by the CLI's plan-usage
event, matched by the event's type and not its text, a stream without
that event giving no reading; a weekly `:quota` refusal (`model-access/FR-066`), read as a
share of 100 at its time. The fit SHALL take each interval between two
consecutive readings of one week in which the share rose, solve the
interval's share rise as the sum of each model's weighted tokens divided
by that model's tokens per percent by non-negative least squares, drop
the intervals whose residual exceeds three median absolute deviations,
and solve again. A model that supplied at least half of the weighted
tokens in fewer than five kept intervals SHALL have no estimate of its
own and SHALL take the smallest estimate among the calibrated models. A
calibration SHALL be stored with the plan it was measured on, and a
plan's figure SHALL be another plan's times the ratio of their entries
in `budget: [plan_ratio:]` (default `max_5x: 1.0, max_20x: 4.0`). With
no source the loop SHALL be uncalibrated: `status` SHALL say so and name
what would calibrate it, and pacing (`coding-loop/FR-062` to
`coding-loop/FR-064`) SHALL gate nothing.

#### Scenario: one model from readings {#coding-loop/FR-061/S1}
- **GIVEN** a synthetic stream of one week in which only M1 burns, at 10000 weighted tokens per percent, with a share reading every two hours
- **WHEN** the loop calibrates
- **THEN** M1's estimate is within 2% of 10000, and `status` names readings as its source

#### Scenario: two models from mixed intervals {#coding-loop/FR-061/S2}
- **GIVEN** a synthetic stream in which M1 burns at 10000 and M2 at 50000 weighted tokens per percent, each supplying most of the burn in at least eight intervals
- **WHEN** the loop calibrates
- **THEN** each model's estimate is within 5% of its true figure

#### Scenario: a person's burst between readings {#coding-loop/FR-061/S3}
- **GIVEN** the stream of S1 plus one interval in which the share rose 6 points while the loop burned 10000 weighted tokens
- **WHEN** the loop calibrates
- **THEN** that interval is dropped, and M1's estimate is within 2% of 10000

#### Scenario: a person's setting wins {#coding-loop/FR-061/S4}
- **GIVEN** the readings of S1 and `budget: [weekly_tokens: [M1: 2000000]]`
- **WHEN** the loop calibrates
- **THEN** M1's figure is 20000 per percent, and `status` names the setting as its source

#### Scenario: a calibration carried to the other plan {#coding-loop/FR-061/S5}
- **GIVEN** M1 calibrated at 10000 per percent on `:max_5x` and the default `plan_ratio:`
- **WHEN** a person sets `plan: :max_20x`
- **THEN** M1's figure is 40000 per percent, and `status` says it was measured on `:max_5x`

#### Scenario: a weekly refusal as the only reading {#coding-loop/FR-061/S6}
- **GIVEN** no share readings and a week in which only M1 burned 1500000 weighted tokens
- **WHEN** a turn is refused for `:quota` with a weekly reset time
- **THEN** M1's figure is 15000 per percent

#### Scenario: a model with too few intervals {#coding-loop/FR-061/S7}
- **GIVEN** the readings of S2 with M3 supplying most of the burn in two intervals
- **WHEN** the loop calibrates
- **THEN** M3's figure equals the smaller of M1's and M2's estimates

#### Scenario: uncalibrated {#coding-loop/FR-061/S8}
- **GIVEN** no `weekly_tokens:`, no share reading and no weekly refusal
- **WHEN** a person runs `status`
- **THEN** it shows the budget as uncalibrated, names `weekly_tokens:` and the CLI's share report as the sources, and the watch defers and refuses no start for the budget

#### Scenario: a plan-usage reading from a recorded stream {#coding-loop/FR-061/S9}
- **GIVEN** a `stream-json` transcript recorded from the agent CLI that holds one plan-usage event, and a second recorded transcript with no plan-usage event whose `result` text mentions a percentage
- **WHEN** the runner reads both
- **THEN** the first gives one reading with the event's share and reset time, and the second gives none

### Requirement: `coding-loop/FR-062` - the loop forecasts the week and `status` shows it

When calibrated, the loop SHALL compute, in percent of the weekly
allowance: used, the last share reading plus the loop's weighted tokens
since it converted per model, or with no reading the loop's weighted
tokens since the reset converted; the ceiling, 100 less `budget:
[reserve:]` times 100 (default reserve 0.25); the rate, used over the
last `budget: [rate_hours:]` hours (default 24, or since the reset when
the week is younger); the forecast, used plus the rate times the hours
to the reset; and today's share, the ceiling less used divided by the
days to the reset. The week SHALL be over pace when the forecast exceeds
the ceiling, SHALL be on pace again only when the forecast falls below
0.95 of the ceiling, and SHALL be under pace when the forecast is below
0.85 of the ceiling. `status` SHALL show the plan, the calibration's
source and age, used, and when a reading exists the loop's own share and
the rest as other use, the forecast, the reserve, the ceiling, today's
share, the pace, the reset, and the time used reaches the ceiling at the
current rate, or "not at the current rate" when that is after the reset
or the rate is zero.

#### Scenario: a week over pace {#coding-loop/FR-062/S1}
- **GIVEN** M1 at 10000 per percent, reserve 0.25, a reset on Monday 00:00, the loop's only burn 300000 weighted tokens of M1 since then of which 120000 in the last 24 hours, and the time Wednesday 00:00
- **WHEN** a person runs `status`
- **THEN** it shows used 30, forecast 90, reserve 25, ceiling 75, today's share 9, over pace, and the ceiling reached on Saturday 18:00

#### Scenario: other use from a reading {#coding-loop/FR-062/S2}
- **GIVEN** the setup of S1 and a share reading of 40 at Wednesday 00:00
- **WHEN** a person runs `status`
- **THEN** it shows used 40, the loop's share 30 and other use 10

#### Scenario: an idle loop {#coding-loop/FR-062/S3}
- **GIVEN** the setup of S1 with no burn in the last 24 hours
- **WHEN** a person runs `status`
- **THEN** it shows forecast 30, under pace, and "not at the current rate" for the ceiling

### Requirement: `coding-loop/FR-063` - over pace, the loop slows down before it refuses

While the week is over pace (`coding-loop/FR-062`), the controller
(`coding-loop/FR-065`) SHALL take its spend-down steps, in order: one
lane fewer while lanes are above their minimum; then, for the
`contained` radius, the next cheaper model in `tune: [tiers:]` when its
first-pass check rate over the window is at least 0.7; then the start
order `:cheapest_first`. Whether or not the controller runs, the watch
SHALL defer the start of each change whose `priority:` is unset or
greater than `budget: [defer_priority:]` (default 2), and `status` SHALL
list it as waiting on the budget's pace with the forecast and the
ceiling. A deferred change SHALL start once the week is on pace again. A
task run in progress, and the next task of a running change, SHALL NOT
be held for pace.

#### Scenario: one lane fewer {#coding-loop/FR-063/S1}
- **GIVEN** the week of `coding-loop/FR-062/S1`, the controller on, lanes 3 within bounds 1 to 3, and no open window
- **WHEN** the controller decides
- **THEN** lanes become 2, the run event names over pace with forecast 90 and ceiling 75, and no start is refused

#### Scenario: a cheaper model for contained work {#coding-loop/FR-063/S2}
- **GIVEN** an over-pace week, lanes at their minimum 1, `tiers: [contained: [M0, M1]]` with M1 in use, and a contained first-pass rate of 0.8
- **WHEN** the controller decides
- **THEN** new contained sessions run on M0, and coupled and critical sessions keep their models

#### Scenario: low priority deferred with the controller off {#coding-loop/FR-063/S3}
- **GIVEN** `tune: [enabled: false]`, an over-pace week, and startable changes A with `priority: 1` and B with no priority
- **WHEN** the watch reads the base
- **THEN** A starts, and `status` lists B as waiting on the budget's pace with the forecast and the ceiling

#### Scenario: back on pace with hysteresis {#coding-loop/FR-063/S4}
- **GIVEN** B deferred in a week with ceiling 75
- **WHEN** the forecast falls to 74, and later to 70
- **THEN** B stays deferred at 74 and starts at 70

### Requirement: `coding-loop/FR-064` - at the ceiling the machine holds, and a start that cannot fit is refused

When used reaches the ceiling (`coding-loop/FR-062`), the loop SHALL
hold the machine with a hold named `budget` (`coding-loop/FR-011`): the
step in progress and its check complete, no coder turn starts, and
`on_wait` runs once with used, the ceiling and the reset. The hold SHALL
lift by itself at the reset, and a person's `resume --budget` SHALL lift
it until the reset. Before a change's first coder turn, next to the
checks of `coding-loop/FR-021`, the loop SHALL refuse the start when the
machine is held for `budget`, or when the change's forecast cost exceeds
the ceiling less used: its open tasks times the median weighted tokens
per closed task of its blast radius over the machine's last 20 closed
tasks of that radius (all radii when fewer than five), converted at its
coder model's figure. A change with no such history SHALL have no
forecast cost. The refusal SHALL name both numbers, spend no coder turn,
and be a run event. A person's `run C --spend-reserve` SHALL start C past
both refusals, as a run event naming the person and the numbers; an
agent actor SHALL be refused `--spend-reserve` and `resume --budget`.

#### Scenario: the ceiling reached mid-turn {#coding-loop/FR-064/S1}
- **GIVEN** a week with ceiling 75 and a coder turn in progress
- **WHEN** used reaches 75
- **THEN** the turn and its check complete, no turn starts on the machine, `on_wait` received used 75, the ceiling and the reset, and at the reset the next turn starts

#### Scenario: a change that does not fit {#coding-loop/FR-064/S2}
- **GIVEN** an on-pace week with used 65 and ceiling 75, M1 at 10000 per percent, a median of 60000 weighted tokens per closed `coupled` task, startable `coupled` change C with four open tasks and D with one
- **WHEN** the watch reads the base
- **THEN** C's start is refused naming 24 and 10 with no coder turn, and D starts

#### Scenario: a person spends the reserve {#coding-loop/FR-064/S3}
- **GIVEN** the setup of S2
- **WHEN** a person runs `run C --spend-reserve`, and the same command runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the person's start runs C with a run event naming the person, 24 and 10, and the agent's is refused

### Requirement: `coding-loop/FR-065` - a deterministic controller moves bounded knobs one step at a time

When `loop: [tune: [enabled:]]` is true (the default), a controller in
the runner, with no model call, SHALL decide at each watch read and
each closed task whether to adjust one knob: lanes (coder turns at once,
never above the machine's limit of `coding-loop/FR-012`), batch size
(`loop: [batch_tasks:]`, the tasks per batched coder session of
`coding-loop/FR-051`, never above its configured value), session budget
(`loop: [session_tokens:]` of `coding-loop/FR-052`, never above its
configured value), the model per
blast radius (a position in `tune: [tiers: [RADIUS: [MODELS]]]`, cheapest
first, default the single model `coding-loop/FR-022` configures), and
the start order among equal priorities (one of `tune: [orders:]`,
default `[:id, :cheapest_first, :fewest_locks_first]`). Each knob SHALL
have a person-set minimum and maximum and SHALL never leave them. A step
SHALL move lanes or batch size by one, the session budget by a tenth of
its configured value, a model by one position, or the order to another
value. Its inputs SHALL be the week's pace (`coding-loop/FR-062`) and,
over the last `tune: [window_tasks:]` closed tasks (default 8): weighted
tokens per closed task, the overflow rate of the session budget, the
first-pass check rate and repairs per task (`coding-loop/FR-034`), the
gate wait share, reviewer findings per change (`coding-loop/FR-019`) and
the lock wait share (`coding-loop/FR-016`), per blast radius where the
knob is per radius. The rules SHALL be a module implementing the
controller's behaviour, `tune: [rules:]` naming a product's own (default
the loop's). After a step the knob's window SHALL stay open, and no
other step SHALL be taken, until both `tune: [dwell_hours:]` (default 6)
have passed and `window_tasks` tasks have closed; a spend-down step of
`coding-loop/FR-063` MAY be taken in an open window, closing it as
interrupted. When a window closes, the controller SHALL compare the
knob's objective over the window with the same figure over the
`window_tasks` closed tasks before the step, and when it is worse by more
than `tune: [tolerance:]` (default 0.10) SHALL step the knob back and not
move it in the same direction for twice the dwell time. A model step
SHALL be skipped when it would put a radius's coder on the model of its
reviewer or fallback.

#### Scenario: one step when two rules fire {#coding-loop/FR-065/S1}
- **GIVEN** an under-pace week, lanes 1 within bounds 1 to 3, batch size 4 within 1 to 6, and an overflow rate of 0.3
- **WHEN** the controller decides, and decides again two hours and three closed tasks later
- **THEN** the first decision lowers the batch size to 3, and the second changes nothing

#### Scenario: a knob at its bound {#coding-loop/FR-065/S2}
- **GIVEN** an under-pace week, lanes 3 within bounds 1 to 3, batch size 6 within 1 to 6, the session budget at its maximum, an overflow rate of 0.1, a first-pass rate of 0.9, no reviewer findings and no lock wait
- **WHEN** the controller decides
- **THEN** no knob moves

#### Scenario: a step that made things worse {#coding-loop/FR-065/S3}
- **GIVEN** an under-pace week, an overflow rate of 0, lanes at their maximum, and batch size 4 within 1 to 6 with 50000 weighted tokens per closed task over the last 8 tasks
- **WHEN** the controller raises the batch size to 5, and 6 hours and 8 closed tasks later the window shows 65000 per closed task
- **THEN** the batch size returns to 4, the run event names 50000 and 65000, and the batch size is not raised again for 12 hours

#### Scenario: an interrupted window {#coding-loop/FR-065/S4}
- **GIVEN** an open window after lanes went from 2 to 3
- **WHEN** the week turns over pace inside the window
- **THEN** lanes return to 2 at once, and the window closes as interrupted

#### Scenario: a model step onto the reviewer's model {#coding-loop/FR-065/S5}
- **GIVEN** an over-pace week, lanes at their minimum, `tiers: [contained: [M3, M1]]` with M1 in use, a contained first-pass rate of 0.8, and M3 the `contained` reviewer's model
- **WHEN** the controller decides
- **THEN** the contained model stays M1, and the start order becomes `:cheapest_first`

#### Scenario: bounded and quiet over any stream {#coding-loop/FR-065/S6}
- **GIVEN** generated synthetic streams of turns, checks, gate waits, lock waits and share readings over four weeks, and generated bounds
- **WHEN** the controller runs over each stream
- **THEN** every knob stays inside its bounds, no two steps fall inside one dwell time unless the second is a spend-down step, and no knob moves back inside twice the dwell time unless a window's verdict or a spend-down step moved it

### Requirement: `coding-loop/FR-066` - every adjustment is a run event the same inputs reproduce

Each step SHALL be a run event naming the knob, the radius when it has
one, the old and new value, the rule, the figures it read, its window,
and the actor: the controller, or the command line or MCP server of
`coding-loop/FR-068`. Each window's close SHALL be a run event naming
the objective before and after, the verdict (kept, stepped back or
interrupted) and its figures. The controller's decision SHALL depend
only on the run events, the settings and the clock, so replaying a
period's run events through it SHALL produce the same steps.

#### Scenario: a step in the log {#coding-loop/FR-066/S1}
- **GIVEN** the step of `coding-loop/FR-063/S1`
- **WHEN** a person runs `log`
- **THEN** it shows lanes from 3 to 2, the over-pace rule, forecast 90 and ceiling 75, the window, and the controller as actor

#### Scenario: a replayed week {#coding-loop/FR-066/S2}
- **GIVEN** a fixture week of run events in which the controller took four steps
- **WHEN** the events are replayed through the controller with the same settings and clock
- **THEN** it takes the same four steps at the same times with the same reasons

### Requirement: `coding-loop/FR-067` - a setting fixes the knobs, and a hold freezes them

With `tune: [enabled: false]` the controller SHALL take no step, and the
knobs SHALL hold their configured values: lanes at the machine's limit,
the batch size and session budget as configured, each radius on the
model `coding-loop/FR-022` names, and the order `:id`. Pacing's deferral
and the `budget` hold (`coding-loop/FR-063`, `coding-loop/FR-064`)
SHALL still apply. `pause --tune` SHALL set a hold named `tune`
(`coding-loop/FR-011`) under which the controller takes no step and the
knobs keep their current values, and `resume --tune` SHALL lift it.

#### Scenario: fixed knobs {#coding-loop/FR-067/S1}
- **GIVEN** `tune: [enabled: false]` and the fixture week of `coding-loop/FR-066/S2`
- **WHEN** the loop runs through it
- **THEN** no step is recorded, the knobs keep their configured values, and the deferrals of the over-pace days still happen

#### Scenario: a frozen controller {#coding-loop/FR-067/S2}
- **GIVEN** the controller had moved lanes to 2
- **WHEN** a person runs `pause --tune` and the week turns over pace
- **THEN** lanes stay 2 and no step is recorded until `resume --tune`

### Requirement: `coding-loop/FR-068` - the orchestrator tunes within bounds, and only a person widens them

`mix lagrange.loop tune` SHALL show each knob's value, bounds, open
window and last step. `tune KNOB VALUE --reason TEXT` SHALL set a knob
within its bounds as a step of its actor (`coding-loop/FR-066`) that
opens a window the controller does not step back before it closes,
except by a spend-down step (`coding-loop/FR-063`), and SHALL refuse a value outside the bounds naming the bound, and an agent
actor. `tune --dry-run` SHALL print the controller's next decision and
change nothing. No command SHALL change a bound, the reserve, the plan
or `weekly_tokens:`; they are read from the product's settings. When a
rule has asked to move a knob past its bound without a break for twice
the dwell time, the inbox (`coding-loop/FR-037`) SHALL list the knob, its bound,
the rule and its figures, and `on_wait` SHALL run once for it.

#### Scenario: the orchestrator lowers lanes {#coding-loop/FR-068/S1}
- **GIVEN** lanes 3 within bounds 1 to 3
- **WHEN** a chat calls the `tune` tool with lanes 2 and a reason
- **THEN** lanes become 2, the run event names the MCP server and the reason, and a window opens

#### Scenario: outside the bounds {#coding-loop/FR-068/S2}
- **WHEN** `tune lanes 5` runs with a maximum of 3
- **THEN** it refuses naming the maximum 3, and lanes are unchanged

#### Scenario: an agent tunes {#coding-loop/FR-068/S3}
- **WHEN** `tune lanes 2` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** it refuses, and lanes are unchanged

#### Scenario: a controller pinned at its bound {#coding-loop/FR-068/S4}
- **GIVEN** lanes at their maximum 3, batch size at its maximum, an under-pace week, a gate wait share of 0.1 and no lock wait
- **WHEN** 12 hours pass with the lanes rule asking for more
- **THEN** the inbox lists lanes, the maximum 3, the rule and its figures, and `on_wait` ran once

#### Scenario: a dry run {#coding-loop/FR-068/S5}
- **GIVEN** the setup of `coding-loop/FR-063/S1`
- **WHEN** `tune --dry-run` runs
- **THEN** it prints lanes from 3 to 2 with the over-pace rule, and lanes stay 3

### Requirement: `coding-loop/FR-069` - one metrics surface for the person, the orchestrator and the controller

`mix lagrange.loop metrics` and its MCP tool SHALL print, with `--weeks
N` (default 1) and `--json`, per week: the plan, the calibration and its
source, used, the loop's share and other use, the forecast or the final
figure, weighted and raw tokens per model, tasks closed, converged and
parked, weighted tokens per closed task, the first-pass check rate,
repairs per task, the overflow rate, the gate wait share, reviewer
findings per change, the lock wait share, and steps taken and stepped
back per knob; and per tier, each pair of model and blast radius: tasks
closed, weighted tokens per closed task, the first-pass check rate,
repairs per task, reviewer findings per change and the overflow rate.
The controller SHALL read its figures from the same computation, so the
figures a step names SHALL equal what `metrics` prints for that moment.
`status` SHALL show the budget of `coding-loop/FR-062`, each knob's
value and bounds, and the open window. A figure from turns that reported
no usage SHALL be marked incomplete.

#### Scenario: two weeks by tier {#coding-loop/FR-069/S1}
- **GIVEN** a fixture of two weeks with contained tasks on M0 and M1 and coupled tasks on M1
- **WHEN** a person runs `metrics --weeks 2 --json`
- **THEN** it holds one row per week with every figure above, and tier rows for M0 contained, M1 contained and M1 coupled

#### Scenario: the chat reads the same {#coding-loop/FR-069/S2}
- **WHEN** a chat calls the `metrics` tool with two weeks
- **THEN** it returns the JSON `metrics --weeks 2 --json` prints

#### Scenario: a step agrees with the metrics {#coding-loop/FR-069/S3}
- **GIVEN** the fixture week of `coding-loop/FR-066/S2`
- **WHEN** `metrics` is computed at each step's time
- **THEN** every figure each step names equals the figure `metrics` gives for that time
