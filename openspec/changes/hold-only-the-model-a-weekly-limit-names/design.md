## Context

`Lagrange.Loop.LimitHold.place/4` writes a `Hold` with target `limit:<account>` (`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:17-30`); a turn waits for it before it starts (`Lagrange.Loop.Accounts`). `Stream.limit/1` gives `kind` `:quota` or `:rate_limit` from the rejected `rate_limit_event`'s `rateLimitType` (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:241-276`). Readers of `until/1`: `packages/lagrange_loop/lib/lagrange/loop/accounts.ex:348` (`take`), `packages/lagrange_loop/lib/lagrange/loop/sessions.ex:182` and `:237`. Readers of `uses/0`: `packages/lagrange_loop/lib/lagrange/loop/launch_window.ex:226`, `packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:460`, `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:2227`. Readers of the target string: `packages/lagrange_loop/lib/lagrange/loop/account_state.ex:20`, `packages/lagrange_loop/lib/lagrange/loop/forecast.ex:263`, `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:485` and `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:590`, `packages/lagrange_loop/lib/lagrange/loop/tokens.ex:100`. The runner records `limit_hold` and opens an orchestrator notice keyed `limit:<account>:<until>` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3560-3571`).

## Evidence

- `strings` over the agent CLI 2.1.340 binary on 2026-12-09: rate-limit types `five_hour`, `seven_day`, `seven_day_opus`, `seven_day_sonnet`.
- `mix lagrange.loop metrics --tokens --days 7` on 217, week to 2026-12-08: the account was held 4923 minutes, all on the seven-day window, while 97.5% of coder turns ran on opus.
- `packages/lagrange_loop/lib/lagrange/loop/tokens.ex:18-19` and `:246` list only `five_hour` and `seven_day` windows.
- Transcripts on 217, seven days to 2026-12-09: 17013 main-chain calls, of them 16132 on opus, 295 on sonnet and 586 synthetic. Until `route-each-task-by-its-tier` lands, almost no turn could use a free sonnet window.

## Goals / Non-Goals

Goals: a model's spent window stops only that model's turns; the loop keeps working on tasks it can still run. Non-goals: proposal.md.

## Decisions

- **Family from the type, not from the turn's model.** The CLI names the window it refused; a turn on sonnet refused on `seven_day_opus` (if that ever happens) still holds opus, not sonnet.
- **Target `limit:<account>@<family>`.** `@` does not occur in an account path, so `"limit:" <> rest` readers split it with one `String.split(rest, "@", parts: 2)`; every reader keeps its prefix filter. A separate prefix would hide the hold from the forecast and health pass.
- **A held task holds the rest of its change, never more.** Tasks of one change build on each other in order, so a held `deep` 1.1 skips 1.2 too, through the same skipped record a `{hold:}` marker writes (`coding-loop/FR-430`, `packages/lagrange_loop/lib/lagrange/loop/tasks.ex:93-106`). Other changes of the run go ahead. No new scheduler: the run already skips and records per change (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:754-765`).
- **The escalation entry counts.** A `standard` task whose next attempt would escalate to `deep` is held when opus is; running it again on sonnet would undo the escalation rule.
- **`until/1` stays account-wide; `until/2` adds the family.** `Accounts.take` must still hand out an account held only for opus, or a sonnet turn would wait for opus; the runner, which knows the turn's entry, asks `until/2`. Every caller of `until/1` keeps its meaning.
- **`@` is refused in account paths at config load**, so the split of a target can never misread a path as a family.
- **Unknown families hold the account.** A `seven_day_<x>` whose `<x>` matches no configured entry's model holds the whole account, the safe reading.

## Risks / Trade-offs

- [The CLI drops or renames the per-model types] -> they fall back to `seven_day`, an account hold, as today.
- [Sonnet turns run until the account-wide window is spent too] -> that is the point; the account-wide hold still applies when it comes.
- [A change's tasks are mostly `deep` and the opus window is spent] -> the change waits from its first held task on; its earlier `gate`/`mechanical`/`standard` tasks still run; review of the change waits for its reviewer entry's family.
- [Sonnet keeps spending while opus is held, so the account-wide `seven_day` window runs out sooner] -> the guard metric below watches the account-wide held minutes; the forecast already reads both windows.
- [A family matches by substring, so `opus` matches `claude-opus-5-5` and `opus`] -> intended; a model name that holds two families (none today) takes the first configured match, and `coding-loop/FR-2168/S3` pins the no-match case.
- [The event has no reset time] -> the default span of `coding-loop/FR-013`, as today.

## Forward review

### Related changes

- `route-each-task-by-its-tier`: depends; supplies the per-task entry whose family is checked.
- `measure-token-use-cache-reuse-and-limit-windows`: its window list gains the per-model windows.
- `one-loop-parallel-accounts` (memory, no change yet): independent; accounts stay one per hold.

### Options

Two-way door: without per-model types the code path is today's.

### Load and time budget

One extra hold lookup per turn start (`until/2`).

### Complexity

O(ready tasks) to find a free one.

### Resource bounds

Holds accumulate per target as they do today (`place` is an insert) and readers take the latest; the families are the configured models' (three today), so a refusal adds at most one row per window reset.

### Recursion and re-entry

A held turn is never started, so it cannot place a second hold for the same window.

### Failure and degraded mode

A hold that cannot be read: the turn waits, as today.

### Security and tenancy

No tenant data; holds are loop state.

### Public interface

Hold target form `limit:<account>@<family>`; `family` in the `limit_hold` event and the notice key. Readers inside the package only.

### Observability

`limit_hold` events and `metrics --tokens` name the family; held minutes are shown per account and per family.

Metric `limit_held_minutes_per_week`, from `metrics --tokens --days 7`:
- Baseline: 4923 held minutes in the week to 2026-12-08, all account-wide.
- Target: in a week with a per-model refusal, minutes that `standard` and `mechanical` tasks wait on a family hold are 0, and total held minutes per task closed fall below the baseline week's.
- Guard: account-wide `seven_day` held minutes stay at or below 4923 per week; if they rise two weeks running, the per-family hold is not worth its spend and the change is reviewed.

### Second and third step

With per-family holds measured, decide whether `deep` may fall back to sonnet when opus is held for longer than a set time.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:17`,
`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:86`,
`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:275-276`,
`packages/lagrange_loop/lib/lagrange/loop/tokens.ex:100`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3560-3571`.
