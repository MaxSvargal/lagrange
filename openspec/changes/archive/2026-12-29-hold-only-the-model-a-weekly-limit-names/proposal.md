## Why

Owner, 2026-12-09 (translated), on holding only the model a weekly limit names: "Limits: OK, apply."

A refused usage limit holds the whole account (`coding-loop/FR-013`, `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:1-8`): the target is `limit:<account>`, and every coder turn on that account waits for it. Before this week every turn ran on opus, so it made no difference. Once `route-each-task-by-its-tier` sends most turns to sonnet and haiku, it does. The agent CLI reports per-model weekly windows: the rate-limit types `seven_day_opus` and `seven_day_sonnet` appear in CLI 2.1.340 beside `five_hour` and `seven_day`. `Stream.limit/1` reads any type containing `seven_day` as `:quota` (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:275-276`), and `LimitHold.observe/2` knows only `seven_day` (`limit_hold.ex:86`). So when the opus window runs out, sonnet and haiku tasks that the account could still run wait too. The Lagrange loop's account was held 4923 minutes in the week to 2026-12-08 (`mix lagrange.loop metrics --tokens --days 7`).

## What Changes

- **`coding-loop/FR-2168`: a per-model weekly limit holds only that model.** A rejection whose rate-limit type is `seven_day_<family>` (today `seven_day_opus`, `seven_day_sonnet`) places the hold `limit:<account>@<family>`, which holds only turns whose entry's model belongs to that family. `five_hour`, `seven_day` and a refusal read from text alone still hold the whole account, as today. A held task holds the rest of its own change (later tasks build on it), recorded like a `{hold:}` marker; the run's other changes go ahead, and the run waits only when every picked task is held. A family no entry uses holds the whole account. Every reader of `limit:` targets (the account state, the forecast, the health pass, the token report) reads `@<family>` as a hold on that account for that family. The usage readings of `observe/2` keep a reading per window, the per-model ones included.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2168` (added).

## Non-Goals

- Running a held tier on another model. A `deep` task whose opus window is spent waits; moving it to sonnet would change what was decided for it. A product can map `deep` to sonnet in `.gatehouse.exs` if it wants that.
- Choosing an account per model. Several accounts and their pool (`one-loop-parallel-accounts`) are their own change.
- A haiku window. The CLI reports none; haiku turns follow the account-wide windows.

## Metric

- `limit_held_minutes_per_week` (`metrics --tokens --days 7`). Baseline: 4923 minutes in the week to 2026-12-08, all account-wide, one opus refusal stopping every turn. Target: in a week with a per-model refusal, `standard` and `mechanical` tasks wait 0 minutes on a family hold. Guard: account-wide `seven_day` held minutes stay at or below 4923 a week (sonnet spending while opus is held must not run the account window out sooner). Details in design.md, Observability.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex` (`limit/1` returns the family), `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex` (target per family, `observe/2` windows), `packages/lagrange_loop/lib/lagrange/loop/accounts.ex` and `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (start a turn only when its entry's family is free; pick the next free task), `packages/lagrange_loop/lib/lagrange/loop/account_state.ex`, `packages/lagrange_loop/lib/lagrange/loop/forecast.ex`, `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`, `packages/lagrange_loop/lib/lagrange/loop/tokens.ex` (read `@<family>`).
- Products: none.
