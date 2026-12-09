## Context

`Lagrange.Loop.LimitHold.place/4` writes a `Hold` with target `limit:<account>` (`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:17-30`); a turn waits for it before it starts (`Lagrange.Loop.Accounts`). `Stream.limit/1` gives `kind` `:quota` or `:rate_limit` from the rejected `rate_limit_event`'s `rateLimitType` (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:241-276`). Readers of the target: `packages/lagrange_loop/lib/lagrange/loop/account_state.ex:20`, `packages/lagrange_loop/lib/lagrange/loop/forecast.ex:263`, `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:485` and `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:590`, `packages/lagrange_loop/lib/lagrange/loop/tokens.ex:100`. The runner records `limit_hold` and opens an orchestrator notice keyed `limit:<account>:<until>` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3560-3571`).

## Evidence

- `strings` over the agent CLI 2.1.340 binary on 2026-12-09: rate-limit types `five_hour`, `seven_day`, `seven_day_opus`, `seven_day_sonnet`.
- `mix lagrange.loop metrics --tokens --days 7` on 217, week to 2026-12-08: the account was held 4923 minutes, all on the seven-day window, while 97.5% of coder turns ran on opus.
- `packages/lagrange_loop/lib/lagrange/loop/tokens.ex:18-19` and `:246` list only `five_hour` and `seven_day` windows.

## Goals / Non-Goals

Goals: a model's spent window stops only that model's turns; the loop keeps working on tasks it can still run. Non-goals: proposal.md.

## Decisions

- **Family from the type, not from the turn's model.** The CLI names the window it refused; a turn on sonnet refused on `seven_day_opus` (if that ever happens) still holds opus, not sonnet.
- **Target `limit:<account>@<family>`.** `@` does not occur in an account path, so `"limit:" <> rest` readers split it with one `String.split(rest, "@", parts: 2)`; every reader keeps its prefix filter. A separate prefix would hide the hold from the forecast and health pass.
- **Skip, do not reorder dependencies.** The runner picks the next ready task in its normal order whose entry is free; a task that waits on a held one by dependency stays waiting, as it does today for any blocked task.
- **Unknown families hold the account.** A `seven_day_<x>` whose `<x>` matches no configured entry's model holds the whole account, the safe reading.

## Risks / Trade-offs

- [The CLI drops or renames the per-model types] -> they fall back to `seven_day`, an account hold, as today.
- [Sonnet turns run until the account-wide window is spent too] -> that is the point; the account-wide hold still applies when it comes.
- [A change's tasks are mostly `deep` and the opus window is spent] -> the change waits, its `gate`/`mechanical`/`standard` tasks may go ahead in order; review of the change waits for its reviewer entry's family.

## Forward review

### Related changes

- `route-each-task-by-its-tier`: depends; supplies the per-task entry whose family is checked.
- `measure-token-use-cache-reuse-and-limit-windows`: its window list gains the per-model windows.
- `one-loop-parallel-accounts` (memory, no change yet): independent; accounts stay one per hold.

### Options

Two-way door: without per-model types the code path is today's.

### Load and time budget

One extra hold lookup per turn start.

### Complexity

O(ready tasks) to find a free one.

### Resource bounds

At most one hold per account per family.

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

### Second and third step

With per-family holds measured, decide whether `deep` may fall back to sonnet when opus is held for longer than a set time.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:17`,
`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:86`,
`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:275-276`,
`packages/lagrange_loop/lib/lagrange/loop/tokens.ex:100`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3560-3571`.
