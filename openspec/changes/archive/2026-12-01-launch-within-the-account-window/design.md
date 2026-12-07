## Context

Accounts are Max subscriptions with a 5-hour window and a weekly limit. The loop learns an account is spent only when a turn is refused (`LimitHold.guard/4`). Lane launches by the orchestrator and the steward (`coding-loop/FR-911`) pick an account by running lanes and holds, not by what the window can still hold.

## Goals / Non-Goals

Goals: no launch into a window that cannot hold it; sonnet for mechanical work when the window is short; one alert per window. Non-goals: see the proposal.

## Decisions

### D1. The window is read, not guessed

`Lagrange.Loop.LaunchWindow.remaining(account, now)` returns `{:ok, %{used: u, resets_at: t}}` or `:unknown`. `used` is the newest `utilization` of `LimitHold.uses/0` for the 5-hour rate-limit type. When the use row is older than the window or absent, the usage records of the account's turns since the window start (window start is the reset time minus 5 hours, else the first turn of the last 5 hours) are summed as a lower bound. `:unknown` never defers: an account whose window cannot be read launches as today.

### D2. The cost of a launch is the brief's estimate

The expected cost is the brief's `session_tokens` (the loop's budget field), else the median of the account's last 10 launches of the same task kind. A launch fits when `used + cost <= window_size`, with the window size a per-account setting (default from the calibrated weekly allowance divided by the weekly window count, `coding-loop/FR-061`).

### D3. Defer, do not drop

A deferred launch is a plan row with state `deferred` and the reset time. The pass that sees the reset passes the launch again. A caller may ask for a refusal (`on_short: :refuse`) so the orchestrator's script gets a nonzero exit and the reason on its output.

### D4. The model choice

`mechanical?` comes from the plan entry's kind (draft, merge-main, id, doc). The pick is: the briefed model if it fits; else sonnet if the task is mechanical and sonnet's cost (the cost scaled by the model's price ratio from the weekly ledger of `coding-loop/FR-060`) fits; else defer. The chosen model is written to the launch record.

### D5. One alert per window

The health pass finds `launch:deferred:ACCOUNT:RESET` while at least one launch is deferred in that window. The key carries the reset, so a new window is a new item and a window's second deferral only changes the count in the item's text.

## Risks / Trade-offs

- `utilization` is a fraction the provider reports per event; between events it is stale. The lower-bound sum covers a window with no event, and an unreadable window never blocks.
- A wrong cost estimate defers too much or too little; the median of past launches corrects it over a week.
- Sonnet on a mechanical task may need a rerun; the record makes that countable.

## Evidence

1. Owner brief 2026-11-28: the dev1 window was spent in about 1.5 h by 11 opus lanes plus loop turns; every lane stopped with "You've hit your limit" at 19:05Z and needed a timed resume.
2. `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:105` writes `account.limit:ACCOUNT` use rows and `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:115` reads them (`uses/0`); no launch path calls `uses/0`.
3. `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:133` (`guard/4`) is the only place a limit changes behaviour, and it acts after the refusal.
4. `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1371` (`limits/2`) prints `turns:` only.
5. `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:14` yields each model call's usage; `packages/lagrange_loop/lib/lagrange/loop/agent/transcript.ex:57` totals it per turn.
6. Related approved changes: `start-a-due-lane-on-an-account-with-headroom-and-move-it-on-a-limit` (`coding-loop/FR-911`, `coding-loop/FR-912`) and `pace-the-loop-to-a-weekly-budget-and-tune-it-live` (`coding-loop/FR-070`); no open draft covers a window-cost deferral (grep of `openspec/changes` and `mix gatehouse.openspec.roadmap --json`, 2026-11-29, lagrange@d5847eede).
