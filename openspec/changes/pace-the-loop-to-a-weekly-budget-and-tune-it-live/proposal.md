## Why

The loop's coders run on agent accounts, each a Max subscription with
its own limits, and a limit and its usage belong to one account. A
server loop may spend its account to the hard limit: fitting the weekly
limit within the week is desirable, but a burst of changes is normal and
is not throttled, deferred or held. Today the loop learns an account is
spent only when a turn is refused for `:quota` (`coding-loop/FR-013`),
and nobody sees the week coming: the figures are not kept, so a person
cannot tell whether a week will fit or what a burst cost. The owner
directed on 2026-11-08 that this change report and advise, never slow
the loop: the ledger, forecast and report stay, and the only hold on
volume is the provider's hard refusal. The same change keeps the
live controller: it analyses the agent system's metrics in real time
and corrects its settings for optimal, predictable and balanced work.

The knobs exist or are being added: the machine's turn limit
(`coding-loop/FR-012`), the start order (`coding-loop/FR-016`), the
model per role and blast radius (`coding-loop/FR-022`), and the batched
coder sessions with their per-session context budget `loop:
[session_tokens:]` and its overflow figures (added to
`run-a-change-through-a-coding-loop` by a concurrent lane). Nothing
reads the figures and moves the knobs, so a person sets them once and
they stay wrong as the work changes.

## What Changes

- **A weekly ledger per account** (`coding-loop/FR-060`). Each turn's
  tokens are recorded per agent account, model and week, and summed as
  weighted tokens with per-class weights (input, cache creation, cache
  read, output). The week runs from the `resetsAt` of the account's own
  `seven_day` `rate_limit_event`.
- **A calibrated allowance, not a hardcoded one** (`coding-loop/FR-061`).
  `loop: [plan: :max_5x | :max_20x]` names the plan. The weighted tokens
  per percent of the weekly allowance are fitted per account and model
  from the `utilization` the account's own `rate_limit_event`s report,
  from a weekly `:quota` refusal, or set by a person with `budget:
  [weekly_tokens:]`. A calibration on one plan predicts the other by
  `budget: [plan_ratio:]`.
- **An advisory forecast and report** (`coding-loop/FR-062`,
  `coding-loop/FR-070`). Per account the loop forecasts the week from its
  trailing rate; `status` shows used, forecast, reserve (`budget:
  [reserve:]`, default 0, a product may set one for an account shared
  with people), the day the account runs out at the current rate, and
  the reset. A forecast over the ceiling is reported and `on_wait` runs
  once per crossing and once per new `surpassedThreshold`. Nothing
  slows: no deferral, lane cut, admission threshold or held start for
  pace. The only volume hold is `coding-loop/FR-013`.
- **A live controller** (`coding-loop/FR-065` to `FR-068`). A
  deterministic controller in the runner, no model in it, adjusts five
  bounded knobs (lanes, batch size, session budget, model tier per blast
  radius, start order among equal priorities) from the rolling task
  figures, never from pace: one small step at a time, a measured window
  before and after, a dwell time and hysteresis against oscillation, a
  revert when the step made things worse. Every step is a run event with
  its reason and figures. `tune: [enabled: false]` fixes the knobs;
  `pause --tune` freezes them live. The orchestrator may set a knob within
  its bounds with `tune`; widening a bound is the person's edit, and a
  controller pinned at a bound asks through the inbox.
- **One metrics surface** (`coding-loop/FR-069`). `mix lagrange.loop
  metrics` and its MCP tool print the per-account, per-week and per-tier
  rollups the controller decides from, and `status` shows the budget
  block and the knobs.

Dropped from the approved draft by the owner's direction: slowing down
over pace, the deferral of low-priority starts, the ceiling hold, the
forecast-cost start refusal and `--spend-reserve` (ids
`coding-loop/FR-063` and `coding-loop/FR-064`, not reused;
`design.md`, "Deferred").

## Non-Goals

- Forecasting, pacing or ledgering the `five_hour` window. Its latest
  reading is shown in `status`; a refusal for it is the wait of
  `coding-loop/FR-013`.
- Any throttle, deferral, hold, lane cut or start refusal for pace,
  forecast, ceiling or reserve. The forecast is advice.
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
- Summing accounts. A limit and its usage belong to one account; the
  ledger, calibration, forecast and report never combine two.
- Several machines sharing one account as one ledger. Each machine
  keeps its own ledger; the account's reading, when present, already
  counts every use of the account.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-060` to `coding-loop/FR-062`, `coding-loop/FR-065` to `coding-loop/FR-070`.

## Impact

- `packages/lagrange_loop`: the per-account weekly ledger, the
  calibration, the forecast and the notice, the controller
  (`Lagrange.Loop.Tune`, rules behind a behaviour), the `tune` hold
  target, `mix lagrange.loop tune` and `metrics` and their MCP tools, the
  budget block and the knobs line in `status`; `loop:` keys `plan`,
  `budget: [weekly_tokens:, reserve:, plan_ratio:, weights:,
  rate_hours:]` and `tune: [enabled:, rules:, dwell_hours:,
  window_tasks:, tolerance:, lanes:, batch_tasks:, session_tokens:,
  tiers:, orders:]`. No `budget` hold target and no start check.
- `packages/lagrange_model_access`: `Cli.Events` reads each
  `rate_limit_event` (`status`, `resetsAt`, `rateLimitType`,
  `utilization`, `surpassedThreshold`) and per-model usage from the
  `result` event's per-model map.

## Consumers

- RESHER: its loop runs on its own agent accounts; it gets a report per
  account of whether the week fits and a notice when it will not, with no
  change to how fast the loop works. Cost: one setting (`plan:`), and
  `reserve:` only for an account shared with people. Escape hatch:
  `tune: [enabled: false]` fixes the knobs, and no calibration source
  leaves the forecast out.
- axonn, Reelsberry. Cost: none until they adopt the loop.
