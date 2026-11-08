## Context

The loop's coders, planners and reviewers run through the agent CLI
signed in to an agent account, a Max subscription (`coding-loop/FR-007`).
Each account has its own limits and its own usage, reported in the
account's own turns as `rate_limit_event`s in the `stream-json` output:
`status`, `resetsAt`, `rateLimitType` (`five_hour` or `seven_day`),
`utilization` and `surpassedThreshold`. The owner directed on
2026-11-08 that a server loop may spend its account to the hard limit:
fitting the weekly limit within the week is desirable, but a burst of
changes is normal and is not throttled, deferred or held. This change
therefore keeps the ledger, forecast and report as advice and moves no
start, lane or turn for them. The loop already records every turn's
tokens (`coding-loop/FR-022`), rolls up task figures
(`coding-loop/FR-034`, `coding-loop/FR-024`), holds a machine on a
refusal (`coding-loop/FR-013`, which another lane makes per account) and
has a turn limit, a start order and per-radius models a person sets
(`coding-loop/FR-012`, `FR-016`, `FR-022`). A concurrent lane adds
batched coder sessions with a per-session budget `loop: [session_tokens:
220_000]`, overflow figures and per-tier figures to
`run-a-change-through-a-coding-loop`. This change reads those figures and
moves the knobs by efficiency, never by pace.

## Decisions

- **The unit is weighted tokens per account and model, not raw tokens and not
  dollars.** Raw counts are dominated by cache reads (a resumed or
  batched session reads its prefix every turn), so they would swamp the
  signal; `total_cost_usd` is the harness's estimate at API prices,
  absent on some turns and changing with the price list. Weights per
  class (`input 1.0, cache_creation 1.25, cache_read 0.1, output 5.0`)
  are the published API price ratios between classes, the best public
  proxy for how the plan meters them. They are configurable, and a
  uniform error in them is absorbed by the calibration, which fits
  tokens per percent per model. Tokens are kept per account and model because one
  percent of the allowance costs a different number of tokens on each.
- **The allowance is calibrated, never shipped.** No token figure for
  `:max_5x` or `:max_20x` is published in a form the loop could check,
  so none is in the code. Sources, in order: a person's
  `weekly_tokens:`; a fit over the `seven_day` readings the account's own
  turns report with their reset time; a weekly `:quota` refusal, which is
  a reading of 100 at a known burn. A reading or refusal calibrates only
  the account that reported it. The fit is non-negative least squares of
  each interval's share rise on the models' weighted tokens, refit after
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
- **The account's own reading is the truth for "used" when present.** It
  counts every use of the account, the person's chats and other
  machines included. The loop's own share is its burn converted; the
  difference is shown as other use, the number a person needs to decide
  whether an account shared with people wants a reserve. Readings are
  never summed across accounts.
- **Default reserve 0.** A server loop owns its account, so the ceiling is
  the whole allowance. A product that shares an account with people sets
  `reserve:` for it from the other use `status` shows. The reserve moves
  the ceiling the forecast is compared with, and nothing else
  (`coding-loop/FR-070`).
- **Forecast from the trailing 24 hours.** A loop's burn follows the
  day (people approve in the day, the loop works at night), so a window
  shorter than a day reads the cycle as a trend, and one longer reacts
  a day late. Forecast at or below the ceiling is the same inequality as
  "the remaining budget spread evenly over the remaining days", which
  `status` shows as today's share.
- **Hysteresis on pace.** Over pace above the ceiling, on pace again
  below 0.95 of it, under pace below 0.85. The gaps keep a forecast that
  hovers at the ceiling from sending a notice at every read: one notice
  per crossing (`coding-loop/FR-070/S3`).
- **Advice, not control.** Pace changes no start, lane, model or order.
  Rejected by the owner's direction of 2026-11-08: a burst of changes is
  normal work the account is there to serve, and a throttle makes the
  person wait for a limit the provider enforces anyway. The loop reports
  a forecast over the ceiling, notifies once per crossing and once per
  new `surpassedThreshold`, and lets the provider's hard refusal
  (`coding-loop/FR-013`) be the only hold on volume.
- **Notices come from the CLI's thresholds and from the forecast.** A
  `surpassedThreshold` the account's `seven_day` event reports is
  announced once per week and account; a forecast over the ceiling is
  announced once per crossing. Both go through `on_wait`
  (`coding-loop/FR-010`) and neither holds anything.
- **The controller is code, rules behind a behaviour.** It is a pure
  function of run events, settings and clock, so a week replays to the
  same steps (`coding-loop/FR-066/S2`) and a property over generated
  streams checks its bounds and quiet (`coding-loop/FR-065/S6`). The
  rules are a module (`Lagrange.Loop.Tune.Rules`, default) behind a
  behaviour a product may replace, which keeps rules out of settings
  data (`package_surface`). The default rules, first that fires wins:

  | # | When | Step | Objective at window close |
  |---|------|------|---------------------------|
  | 1 | overflow rate > 0.2 | batch size -1; else session budget +1/10 | overflow rate |
  | 2 | a radius with first-pass < 0.5, repairs per task > 1.0 or reviewer findings per change > 3 | that radius's model one dearer | first-pass rate |
  | 3 | lock wait share >= 0.3 | order `:fewest_locks_first` | lock wait share |
  | 4 | gate wait share < 0.3, lock wait share < 0.3 | lanes +1 | closed tasks per hour |
  | 5 | overflow rate < 0.05 | batch size +1 | weighted tokens per closed task |
  | 6 | overflow rate 0 over two closed windows | session budget -1/10 | weighted tokens per closed task |

  No rule reads pace, forecast or ceiling. A rule that would lower lanes,
  a tier or the order to save budget is deferred (below).

  Thresholds come in pairs with a gap (overflow up at 0.2, down at
  0.05). A gate wait share at or above 0.3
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
  first-pass rate moves by more than one task's noise.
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
  controller left them (for a person investigating a week). The ledger,
  forecast and notices run in both.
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
  number reports a week as fitting that does not, a wrong low one cries wolf.
- **Forecasting the five-hour window.** The account's `five_hour` event
  is read and shown in `status`; a forecast over it would only feed a
  throttle, which the owner ruled out. A refusal for it is a wait under
  `coding-loop/FR-013`.
- **Pacing the loop to the week.** A deferral, lane cut or held start
  for pace, rejected by the owner on 2026-11-08 (see "Deferred").
- **A continuous controller (PID) or a bandit over knob settings.** Both
  move several knobs or move them continuously, so no step's effect is
  attributable, and both need far more samples than a loop closes in a
  week (tens of tasks). Discrete steps with windows are slower and
  explainable.
- **Dollars as the ledger unit.** See the first decision.
- **A daily cap instead of a weekly forecast.** A cap blocks a busy day
  that the rest of the week could cover; the forecast only reports.

## Reuse record

- `Lagrange.ModelAccess.Cli.Events.extract_usage/1` and
  `Lagrange.ModelAccess.Usage` for the per-turn counts; the per-model
  map of the `result` event and the CLI's rate-limit event are read in
  `Cli.Events` next to them (`engine_harness_test.exs` already feeds a
  `rate_limit_event`).
- `Lagrange.ModelAccess.Backend.Refusal` (`:quota`, `retry_after_ms`)
  and `model-access/FR-066`, for the weekly refusal as a calibration
  point and its reset.
- The holds table of `coding-loop/FR-011`, for the `tune` target; the machine's limit row of `coding-loop/FR-012`, as the
  ceiling over lanes.
- The run events of `coding-loop/FR-022` and the rollups of
  `coding-loop/FR-034`, for the controller's inputs.
- The inbox and `on_wait` of `coding-loop/FR-037` and `FR-010`, for the
  bound item and the forecast notice.
- The MCP server of `coding-loop/FR-009`, which serves every subcommand,
  for the `tune` and `metrics` tools.
- `stream_data`, for the synthetic streams of `coding-loop/FR-065/S6`.
- Not `lagrange_billing` or `metering`: they meter a tenant's spend
  against a price, not one machine's use of a person's subscription.
- Not `Admission`'s `concurrent_run_cap`: per tenant, and skipped for a
  resuming run (the reason `drive-a-loop-from-a-chat-within-limits`
  gives).

## Enforcement

Nothing in the watch's start path, in `run` or in a turn reads the
forecast: `coding-loop/FR-070/S1` and `S2` run the watch over an
over-pace week and assert every start happens. The notice is one
`on_wait` call from the forecast read. Knob bounds are enforced in the one function that applies a step, which
both the controller and `tune` call; the property test drives it over
generated streams. `GATEHOUSE_ACTOR=agent` is refused by `tune`,
and `resume --tune`. A test per
scenario runs the loop over fixture run events and synthetic usage
streams with a fixed clock; no scenario calls a model.

## Assumptions

- The agent CLI reports `rate_limit_event`s with `utilization` and
  `resetsAt` per `rateLimitType` in its event stream on some versions, and
  the unit of `utilization` is fixed by the recorded fixture. Where it
  does not, the loop calibrates
  from a person's setting or the first weekly refusal, and runs
  uncalibrated until then. The field names are fixed by a recorded
  fixture, as `model-access/FR-066` fixes the refusal's.
- The plan meters token classes roughly in proportion to API prices.
  Where it does not, the weights are a setting and the fit absorbs a
  uniform error.

## Risks / Trade-offs

- **The share reading may disappear from the CLI.** The forecast then runs
  on the last calibration, which ages; `status` shows its age, and a
  weekly refusal recalibrates. Worst case is today's behaviour: the
  refusal of `coding-loop/FR-013`.
- **Interactive use biases the fit.** Robust refitting drops bursts, but
  steady interactive use alongside the loop reads as the loop being
  dearer than it is. The error makes the forecast read high, which only
  sends an earlier notice; other use shows in `status`.
- **Small samples.** A week closes tens of tasks; an eight-task window
  is noisy. The tolerance, the dwell and the cool-down trade reaction
  speed for fewer wrong steps; a product with more volume lowers
  `window_tasks`.
- **A step's effect is confounded by the work mix.** A window full of
  hard tasks reads as a worse setting. The verdict compares like radius
  with like where the knob is per radius; residual confounding is why a
  step back bars only one direction, for a limited time.
- **The controller and the person disagree.** The person's bounds and
  `pause --tune` always win, and every step is in `log` with its reason.

## Deferred

Dropped from the draft approved on 2026-11-05 by the owner's direction
in chat on 2026-11-08 (a server loop may spend its account to the hard
limit; no admission threshold, lane cut or deferral for pace; the only
volume hold is the provider's hard refusal, `coding-loop/FR-013`; limits
and usage are per account; no person reserve by default). The ids are
retired and not reused. Build any of it only when a product asks for a
brake on a shared account.

- `coding-loop/FR-063`, slowing down over pace: a lane fewer, a cheaper
  model for `contained` work at a first-pass rate of 0.7, the
  `:cheapest_first` order, and the deferral of starts whose `priority:`
  is unset or above `budget: [defer_priority:]`, released below 0.95 of
  the ceiling.
- `coding-loop/FR-064`, the ceiling hold: a `budget` hold target lifted
  at the reset or by `resume --budget`, the refusal of a start whose
  forecast cost exceeds the ceiling less used, and `run --spend-reserve`
  for a person to start past it.
- `coding-loop/FR-065/S4` (an open window interrupted by a spend-down
  step) and the over-pace rule 1 of the controller table, with the
  pace condition of rules that raised lanes or batch size.
- The default reserve of 0.25 (now 0) and `budget: [defer_priority:]`.

## Open Questions

None.
