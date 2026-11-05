## Why

The loop's coders run on the person's Claude subscription, a Max plan
whose only binding limit is a weekly allowance. Today the loop learns the
allowance is spent when a turn is refused for `:quota`
(`coding-loop/FR-013`): by then the week's budget went to whatever
started first, nothing is left for the person's own interactive work, and
the rest of the week the machine waits. `drive-a-loop-from-a-chat-within-limits`
deferred the token window for exactly this case ("build when a product
needs to leave part of its subscription for people"). RESHER's owner
asked on 2026-11-05 for it, and for more: pace the loop to the week,
keep a share for the person, and analyse the agent system's metrics in
real time and correct its settings for optimal, predictable and balanced
work.

The knobs exist or are being added: the machine's turn limit
(`coding-loop/FR-012`), the start order (`coding-loop/FR-016`), the
model per role and blast radius (`coding-loop/FR-022`), and the batched
coder sessions with their per-session context budget `loop:
[session_tokens:]` and its overflow figures (added to
`run-a-change-through-a-coding-loop` by a concurrent lane). Nothing
reads the figures and moves the knobs, so a person sets them once and
they stay wrong as the work changes.

## What Changes

- **A weekly ledger** (`coding-loop/FR-060`). Each turn's tokens are
  recorded per model and per week, and summed as weighted tokens with
  per-class weights (input, cache creation, cache read, output).
- **A calibrated allowance, not a hardcoded one** (`coding-loop/FR-061`).
  `loop: [plan: :max_5x | :max_20x]` names the plan. The weighted tokens
  per percent of the weekly allowance are fitted per model from the
  plan-usage shares the agent CLI reports, from a weekly `:quota`
  refusal, or set by a person with `budget: [weekly_tokens:]`. A
  calibration on one plan predicts the other by `budget: [plan_ratio:]`.
- **Pacing** (`coding-loop/FR-062` to `FR-064`). The loop forecasts the
  week's use from its trailing rate, keeps `budget: [reserve:]` (default
  0.25) of the week for the person, slows down before it refuses
  (fewer lanes, a cheaper model for contained work, low-priority starts
  deferred), and refuses starts only at the ceiling or for a change whose
  forecast cost does not fit, next to `coding-loop/FR-021`'s checks.
  `status` shows used, forecast, reserve, the day the budget runs out at
  the current rate, and the reset.
- **A live controller** (`coding-loop/FR-065` to `FR-068`). A
  deterministic controller in the runner, no model in it, adjusts five
  bounded knobs (lanes, batch size, session budget, model tier per blast
  radius, start order among equal priorities) from the week's pace and
  the rolling task figures: one small step at a time, a measured window
  before and after, a dwell time and hysteresis against oscillation, a
  revert when the step made things worse. Every step is a run event with
  its reason and figures. `tune: [enabled: false]` fixes the knobs;
  `pause --tune` freezes them live. The orchestrator may set a knob within
  its bounds with `tune`; widening a bound is the person's edit, and a
  controller pinned at a bound asks through the inbox.
- **One metrics surface** (`coding-loop/FR-069`). `mix lagrange.loop
  metrics` and its MCP tool print the per-week and per-tier rollups the
  controller decides from, and `status` shows the budget block and the
  knobs.

## Non-Goals

- Five-hour or other short windows. The owner states the plans bind
  weekly only; a short-window refusal, if one ever comes, is still the
  wait of `coding-loop/FR-013`.
- Hardcoded token allowances per plan. No number is shipped that cannot
  be checked; the allowance comes from data or from a person.
- A model in the control loop. The controller is code; a chat may read
  its figures and call `tune`, never replace it.
- Reading the subscription's meter by any means the agent CLI does not
  offer (scraping a web page, an undocumented endpoint).
- Billing, API-key spend or dollar budgets. `total_cost_usd` stays the
  harness's estimate in `coding-loop/FR-022` and is not the paced unit.
- Widening a bound, the reserve or the plan from the loop. These are the
  person's settings (the escalation list of
  `keep-people-on-the-specs-and-agents-on-the-code`).
- Several machines sharing one subscription as one ledger. Each machine
  paces its own loops; the CLI's share reading, when present, already
  counts every use of the account.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-060` to `coding-loop/FR-069`.

## Impact

- `packages/lagrange_loop`: the weekly ledger, the calibration, the
  pacing gate and the `budget` hold target, the controller
  (`Lagrange.Loop.Tune`, rules behind a behaviour), the `tune` hold
  target, `mix lagrange.loop tune` and `metrics` and their MCP tools,
  the budget block and the knobs line in `status`; `loop:` keys `plan`,
  `budget: [weekly_tokens:, reserve:, plan_ratio:, weights:,
  defer_priority:, rate_hours:]` and `tune: [enabled:, rules:, dwell_hours:,
  window_tasks:, tolerance:, lanes:, batch_tasks:, session_tokens:,
  tiers:, orders:]`.
- `packages/lagrange_model_access`: `Cli.Events` reads the plan-usage
  share and its reset time from the agent CLI's event stream when the
  CLI reports them, and per-model usage from the `result` event's
  per-model map.

## Consumers

- RESHER: its loop runs on the owner's Max plan; it sets `plan:` and
  gets a week that does not run dry by Wednesday and a reserve for the
  owner's own sessions. Cost: two settings (`plan:`, and `reserve:` if
  0.25 is wrong). Escape hatch: `tune: [enabled: false]` fixes the
  knobs, and no calibration source leaves pacing off.
- axonn, Reelsberry. Cost: none until they adopt the loop.
