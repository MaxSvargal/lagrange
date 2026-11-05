## Context

The loop's coders, planners and reviewers run through the agent CLI
signed in to the person's Max subscription (`coding-loop/FR-007`). The
owner states (2026-11-05) that only the plan's weekly allowance binds:
there is no five-hour limit to model. The loop already records every
turn's tokens (`coding-loop/FR-022`), rolls up task figures
(`coding-loop/FR-034`, `coding-loop/FR-024`), holds a machine on a
spent subscription (`coding-loop/FR-013`) and has a turn limit, a start
order and per-radius models a person sets (`coding-loop/FR-012`,
`FR-016`, `FR-022`). A concurrent lane adds batched coder sessions with a
per-session budget `loop: [session_tokens: 220_000]`, overflow figures
and per-tier figures to `run-a-change-through-a-coding-loop`. This
change spends that machinery against the week and moves the knobs from
the figures.

## Decisions

- **The paced unit is weighted tokens per model, not raw tokens and not
  dollars.** Raw counts are dominated by cache reads (a resumed or
  batched session reads its prefix every turn), so they would swamp the
  signal; `total_cost_usd` is the harness's estimate at API prices,
  absent on some turns and changing with the price list. Weights per
  class (`input 1.0, cache_creation 1.25, cache_read 0.1, output 5.0`)
  are the published API price ratios between classes, the best public
  proxy for how the plan meters them. They are configurable, and a
  uniform error in them is absorbed by the calibration, which fits
  tokens per percent per model. Tokens are kept per model because one
  percent of the allowance costs a different number of tokens on each.
- **The allowance is calibrated, never shipped.** No token figure for
  `:max_5x` or `:max_20x` is published in a form the loop could check,
  so none is in the code. Sources, in order: a person's
  `weekly_tokens:`; a fit over the plan-usage shares the CLI reports
  with their reset time; a weekly `:quota` refusal, which is a reading of
  100 at a known burn. The fit is non-negative least squares of each
  interval's share rise on the models' weighted tokens, refit after
  dropping intervals beyond three median absolute deviations: a
  person's own interactive burst raises the share with no loop burn and
  would otherwise bias the figure low. A model with too little data
  takes the smallest calibrated figure, the conservative choice. The
  last four weeks are used so a plan or model change is forgotten
  within a month.
- **Plans differ by a ratio.** `plan_ratio:` defaults to `max_5x: 1.0,
  max_20x: 4.0`, the plans' own names (five and twenty times the base
  usage), not a measurement. A calibration is stored with its plan, so a
  switch carries it over at once, and the first week on the new plan's
  readings corrects the ratio's error by refitting.
- **The CLI's share reading is the truth for "used" when present.** It
  counts every use of the account, the person's chats and other
  machines included, so pacing protects the reserve against all of
  them. The loop's own share is its burn converted; the difference is
  shown as other use, which is the number a person needs to set the
  reserve from data.
- **Default reserve 0.25.** The reserve covers two things: the person's
  interactive use on the same account, and the calibration's error. The
  fit's tolerance in the scenarios is 2 to 5% and a plan switch carries
  the ratio's error until the next readings, so about 10 points is the
  margin; the rest, about 15 points of a week, leaves a person roughly
  two points a day of their own sessions after the loop's ceiling. A
  product whose `metrics` show other use well under 15 lowers it.
- **Forecast from the trailing 24 hours.** A loop's burn follows the
  day (people approve in the day, the loop works at night), so a window
  shorter than a day reads the cycle as a trend, and one longer reacts
  a day late. Forecast at or below the ceiling is the same inequality as
  "the remaining budget spread evenly over the remaining days", which
  `status` shows as today's share.
- **Hysteresis on pace.** Over pace above the ceiling, on pace again
  below 0.95 of it, under pace below 0.85. The gaps keep a forecast that
  hovers at the ceiling from deferring and releasing starts every read.
- **Slow down, then refuse.** Over pace the controller spends down in an
  order that loses least: one lane fewer (work waits, nothing is
  wasted), a cheaper model for `contained` work only when its first-pass
  rate shows the work is within reach (a cheaper model that fails costs
  more), then cheapest-first ordering. Independently, the watch defers
  starts whose `priority:` is unset or above `defer_priority:` (default
  2). Running tasks and the next task of a running change are never held
  for pace: stopping a change halfway wastes its worktree, its build and
  its handoff. The refusal is the last line, at the ceiling or for a
  change whose forecast does not fit, next to `coding-loop/FR-021`'s
  checks, which this change does not edit.
- **A person may spend the reserve.** The reserve is the person's; the
  project principle is not to refuse a person's action unless it harms
  them. `run --spend-reserve` and `resume --budget` start past the
  refusal and the hold as recorded events; an agent actor is refused.
- **The controller is code, rules behind a behaviour.** It is a pure
  function of run events, settings and clock, so a week replays to the
  same steps (`coding-loop/FR-066/S2`) and a property over generated
  streams checks its bounds and quiet (`coding-loop/FR-065/S6`). The
  rules are a module (`Lagrange.Loop.Tune.Rules`, default) behind a
  behaviour a product may replace, which keeps rules out of settings
  data (`package_surface`). The default rules, first that fires wins:

  | # | When | Step | Objective at window close |
  |---|------|------|---------------------------|
  | 1 | over pace | lanes -1; else contained model one cheaper if first-pass >= 0.7; else order `:cheapest_first` | forecast vs ceiling |
  | 2 | overflow rate > 0.2 | batch size -1; else session budget +1/10 | overflow rate |
  | 3 | a radius with first-pass < 0.5, repairs per task > 1.0 or reviewer findings per change > 3, not over pace | that radius's model one dearer | first-pass rate |
  | 4 | lock wait share >= 0.3 | order `:fewest_locks_first` | lock wait share |
  | 5 | under pace, gate wait share < 0.3, lock wait share < 0.3 | lanes +1 | closed tasks per percent |
  | 6 | under pace, overflow rate < 0.05 | batch size +1 | weighted tokens per closed task |
  | 7 | overflow rate 0 over two closed windows | session budget -1/10 | weighted tokens per closed task |

  Thresholds come in pairs with a gap (overflow up at 0.2, down at
  0.05), the same hysteresis as pace. A gate wait share at or above 0.3
  means lanes already queue on gates (`spend-fewer-heavy-runs`), so a
  lane more buys a longer queue, not throughput; lock waits are
  answered by order, since `coding-loop/FR-016` already refuses
  conflicting starts.
- **One step at a time, measured.** A step opens a window that closes
  after `dwell_hours` (6) and `window_tasks` (8) closed tasks, whichever
  is later; a verdict compares the knob's objective with the eight tasks
  before the step and steps back past a 10% tolerance, then bars that
  direction for two dwell times. One step at a time is what makes a
  before and after attributable. Six hours bounds the controller to
  four steps a day; eight tasks is the smallest window in which a
  first-pass rate moves by more than one task's noise. The one exception
  is spend-down while over pace: the budget cannot wait six hours, so it
  closes the open window as interrupted.
- **Bounds are the person's; the orchestrator moves within them.**
  `tune KNOB VALUE --reason` is how the orchestrator applies what it
  reads in `metrics`; `--dry-run` is how it proposes. No command widens a
  bound, the reserve, the plan or `weekly_tokens:`: they are the
  product's settings, and spending more is on the escalation list of
  `keep-people-on-the-specs-and-agents-on-the-code`. A controller that a
  rule keeps pushing at a bound for twice the dwell time puts one inbox
  item up (`coding-loop/FR-037`), so the person decides from figures,
  not from a feeling the loop is slow.
- **Off and frozen are different.** `tune: [enabled: false]` returns
  every knob to its configured value (the escape hatch for a product
  that wants the old behaviour); `pause --tune` keeps the knobs where the
  controller left them (for a person investigating a week). Pacing's
  deferral and the `budget` hold work in both, since they protect the
  reserve, not efficiency.
- **One computation for every reader.** `metrics`, its MCP tool,
  `status` and the controller read one rollup function over the run
  events, so a step's figures and the person's figures cannot disagree
  (`coding-loop/FR-069/S3`). `report` (`coding-loop/FR-024`) stays the
  period report of converged work; `metrics` is the weekly and per-tier
  view the controller decides from.
- **This change is the token window** that
  `drive-a-loop-from-a-chat-within-limits` deferred. That draft keeps
  `coding-loop/FR-012/S2` reserved; this change adds its scenarios under
  its own ids and edits no other draft.
- **The batched-session knobs take the names
  `run-a-change-through-a-coding-loop` gives them** (debt 70 of the
  2026-11-05 register): batch size is `loop: [batch_tasks:]`
  (`coding-loop/FR-051`, default 6) and the session budget is
  `loop: [session_tokens:]` (`coding-loop/FR-052`, default 220000).
  `tune: [batch_tasks:, session_tokens:]` are their bounds, and the
  configured values are the ceilings the controller never passes. One
  name per knob keeps a person's setting, the controller's step and the
  run event pointing at the same thing; a second name here would be a
  setting that silently did nothing.
- **A plan-usage reading is fixed by a recording** (`coding-loop/FR-061/S9`,
  task 1.2). The fit's best source is a field the agent CLI may or may
  not emit, so the reader is written against a recorded real transcript
  that names its CLI version, matched by event type. If no version emits
  it, the readings source is left out by an SCR rather than kept as
  dead code; the setting and the weekly refusal still calibrate.

## Alternatives rejected

- **An LLM tunes the loop.** A model reading the figures and choosing
  settings cannot be replayed, drifts over a long run, loses its state on
  compaction, and spends the very budget it paces. The core's design
  rejects a model holding the loop's state for the same reasons. A chat
  may still read `metrics` and call `tune` within bounds, as a person
  would.
- **Hardcoded plan allowances.** Any number in the code would be
  unverifiable and silently wrong after a plan change; a wrong high
  number spends the person's reserve, a wrong low one idles the loop.
- **Five-hour windows.** The owner states none apply. Modelling one
  would add a second pace that throttles for a limit that does not
  exist; a short-window refusal, if one appears, is already a wait under
  `coding-loop/FR-013`.
- **A continuous controller (PID) or a bandit over knob settings.** Both
  move several knobs or move them continuously, so no step's effect is
  attributable, and both need far more samples than a loop closes in a
  week (tens of tasks). Discrete steps with windows are slower and
  explainable.
- **Dollars as the paced unit.** See the first decision.
- **A daily cap instead of a weekly forecast.** A cap wastes a quiet
  day's budget and blocks a busy day that the rest of the week could
  cover; the forecast spreads the remainder over the remaining days.

## Reuse record

- `Lagrange.ModelAccess.Cli.Events.extract_usage/1` and
  `Lagrange.ModelAccess.Usage` for the per-turn counts; the per-model
  map of the `result` event and the CLI's rate-limit event are read in
  `Cli.Events` next to them (`engine_harness_test.exs` already feeds a
  `rate_limit_event`).
- `Lagrange.ModelAccess.Backend.Refusal` (`:quota`, `retry_after_ms`)
  and `model-access/FR-066`, for the weekly refusal as a calibration
  point and its reset.
- The holds table of `coding-loop/FR-011`, for the `budget` and `tune`
  targets; the machine's limit row of `coding-loop/FR-012`, as the
  ceiling over lanes.
- The run events of `coding-loop/FR-022` and the rollups of
  `coding-loop/FR-034`, for the controller's inputs.
- The inbox and `on_wait` of `coding-loop/FR-037` and `FR-010`, for the
  bound item and the ceiling notice.
- The MCP server of `coding-loop/FR-009`, which serves every subcommand,
  for the `tune` and `metrics` tools.
- `stream_data`, for the synthetic streams of `coding-loop/FR-065/S6`.
- Not `lagrange_billing` or `metering`: they meter a tenant's spend
  against a price, not one machine's use of a person's subscription.
- Not `Admission`'s `concurrent_run_cap`: per tenant, and skipped for a
  resuming run (the reason `drive-a-loop-from-a-chat-within-limits`
  gives).

## Enforcement

The pace gate and the start refusal sit in the watch's start path and in
`run`, before the first coder turn, as `coding-loop/FR-021`'s checks do;
the `budget` hold is a row read before each turn as every hold is.
Knob bounds are enforced in the one function that applies a step, which
both the controller and `tune` call; the property test drives it over
generated streams. `GATEHOUSE_ACTOR=agent` is refused by `tune`,
`--spend-reserve`, `resume --budget` and `resume --tune`. A test per
scenario runs the loop over fixture run events and synthetic usage
streams with a fixed clock; no scenario calls a model.

## Assumptions

- The agent CLI reports a weekly plan-usage share and its reset in its
  event stream on some versions. Where it does not, the loop calibrates
  from a person's setting or the first weekly refusal, and runs
  uncalibrated until then. The field names are fixed by a recorded
  fixture, as `model-access/FR-066` fixes the refusal's.
- The plan meters token classes roughly in proportion to API prices.
  Where it does not, the weights are a setting and the fit absorbs a
  uniform error.

## Risks / Trade-offs

- **The share reading may disappear from the CLI.** Pacing then runs on
  the last calibration, which ages; `status` shows its age, and a
  weekly refusal recalibrates. Worst case is today's behaviour: the
  refusal of `coding-loop/FR-013`.
- **Interactive use biases the fit.** Robust refitting drops bursts, but
  steady interactive use alongside the loop reads as the loop being
  dearer than it is. The error is on the safe side (the loop slows
  early) and other use shows in `status`.
- **Small samples.** A week closes tens of tasks; an eight-task window
  is noisy. The tolerance, the dwell and the cool-down trade reaction
  speed for fewer wrong steps; a product with more volume lowers
  `window_tasks`.
- **A cheaper model on contained work lowers quality.** The step needs a
  first-pass rate of 0.7, its objective is that rate, and rule 3 steps
  the model back up when quality drops; the reviewer still grades every
  change.
- **A step's effect is confounded by the work mix.** A window full of
  hard tasks reads as a worse setting. The verdict compares like radius
  with like where the knob is per radius; residual confounding is why a
  step back bars only one direction, for a limited time.
- **The controller and the person disagree.** The person's bounds and
  `pause --tune` always win, and every step is in `log` with its reason.

## Open Questions

None.
