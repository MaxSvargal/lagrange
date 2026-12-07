## Context

The loop's `turn` event is written from the `stream-json` events the runner reads (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:105`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:3467`). It holds the token classes summed over the turn, the peak context, the account, role, model, change and task. The figures the owner asked for are either missing from it (calls, cache write by TTL, first call's cache figures, limit readings) or not summed anywhere (cache-read share per account, tokens per closed task, limit hits, a forecast without a plan). The limit holds of `coding-loop/FR-013` are rows of `holds` with target `limit:ACCOUNT`, reason `quota refused on ...` or `rate_limit refused on ...`, and the reset in `lifts`.

## Evidence

- Orchestrator on 178, 2026-12-06, 24 h of lane CLI transcripts of dev1bel and dev2bel: 2462 API calls, cache read 218.7 M (98.0%), cache write 4.48 M (2.0%, all 1-hour TTL), uncached 4 k, output 1.40 M, average context per call 90 k.
- Loop turn transcripts under `/home/gate/loops/_loop/sessions`: line types `attachment`, `api-request-*` and one `assistant` line per file; no usage the transcript parser could read.
- `mix lagrange.loop status` on the RESHER loop: `plan: none, weekly_tokens: none, reserve: none`.
- Limit hits: 0 lines in the loop journals in 7 days; the orchestrator logged dev2bel at its 5-hour limit by hand at 2026-12-06 06:38Z.
- `mix lagrange.loop metrics --waste`: top sessions 284 to 656 rounds, peak context 366 k to 790 k.
- `packages/lagrange_loop/test/fixtures/loop/streams/channel_additional_context.jsonl` (CLI 2.1.280): each `usage` carries `cache_creation: {ephemeral_5m_input_tokens, ephemeral_1h_input_tokens}`.
- `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:89`: `observe/2` keeps one `account.limit:ACCOUNT` settings row, the last reading only.

## Goals / Non-Goals

Goals: every figure of the owner's list read from the loop database by one module, a forecast that needs no plan, its error measured, three alerts on the existing path, a daily row and a brief line. Non-goals: proposal.md.

## Decisions

- **D1. The `turn` event is the one source; transcripts are not parsed.** The runner already reads every model call's usage from the stream. The event gains `calls`, `cache_write_5m`, `cache_write_1h`, `first_read`, `first_write` and `readings` (each `rate_limit_event` of the turn: window, status, utilization, reset). The `_loop/sessions` files stay the CLI's; the report counts turns with `usage_reported: false` so a stream with no usage stays visible. Alternative rejected: a parser for the CLI's session format, which is undocumented and changed under us once already.
- **D2. Windows are the CLI's own: `five_hour` is 5 hours, `seven_day` 7 days.** A hold's reason names its kind (`quota` is `seven_day`, `rate_limit` is `five_hour`), its `lifts` time is the reset. No plan or allowance is read.
- **D3. Capacity is learned per account and window**, the median over the 14 days before the forecast time of two samples: the weighted tokens of the account's turns from a hit's window start to the hit, and, once per window instance, the weighted tokens from its start to its reading of highest utilization divided by that utilization, when it is at least 0.1 (one sample per window keeps the forecast linear in the turns).
- **D4. The forecast at time `t`**: the window's reset is the latest reset known at `t` that is after `t` (start = reset less the window), else the window is the span before `t`; used is the weighted tokens since the start; the rate is the last hour's tokens for `five_hour` and the last 24 hours' for `seven_day`; run-out is `t` when used reaches capacity, else `t + (capacity - used) / rate`, none without a capacity or a rate. It is short when the run-out falls before the reset.
- **D5. Forecasts are replayed, not stored.** The forecast is a pure function of the turns and holds up to `t`, so the report replays it at each whole hour of a hit's window before the hit and gives the median absolute error in minutes and the hits no forecast foresaw. Alternative rejected: a stored `window_forecast` row per hour, a second writer whose rows a replay gives back.
- **D6. Cache affinity**: a turn whose change had a turn at most one hour before (the 1-hour TTL every write used) is warm; it is affine when it ran on that turn's account.
- **D7. Prefix breaks by cache figures, no prompt text.** A new-session turn is warm when a new session of the same repository ran on the same account at most one hour before; the repository's prefix is the median `first_read` of its warm new sessions; a warm new session whose `first_read` is under 0.9 of it is a break.
- **D8. Alerts are health findings** (`coding-loop/FR-1617`): `tokens:runout:ACCOUNT:WINDOW` when the forecast at the pass is short and a task run is running; `tokens:cache-read` when the last hour's share is under 0.9 over at least 10 calls; `tokens:per-task` when the last 24 hours' weighted tokens per closed task are at least 1.3 times the 24 hours before, with at least 3 closed tasks in each.
- **D9. Installed through the health pass**: the loop host's `lagrange-health` timer runs `mix lagrange.loop health`; its pass records one `tokens_day` event for the previous UTC day when the machine has none, and the brief's "holds and budget" section gets one line over the 24 hours before the current hour (stable within the hour, so the state hash does not churn).

## Risks / Trade-offs

- [Old `turn` events have no `calls`] -> context per call is taken over turns that recorded calls; the others count in the sums.
- [Capacity from few samples] -> no sample, no forecast; the report says "no capacity" instead of guessing.
- [A hit outside the loop, by a lane on the same account] -> it is not in `holds`; its tokens are not in the turns either, so the learned capacity may run high. The report names the loop's view only.

## Forward review

### Related changes

- `pace-the-loop-to-a-weekly-budget-and-tune-it-live`: related; its calibrated weekly ledger needs a plan, this forecast needs none and stays advice. Neither holds a start.
- `report-agent-waste-every-night`: related; it reads transcripts per session, this reads the `turn` events per turn.
- `coding-loop/FR-1876` (archived `launch-within-the-account-window`): independent; its launch gate reads a configured window size, this report learns one.

### Options

Two-way door: new event fields and a read-only module; dropping them loses no state.

### Load and time budget

One read of the `turn`, `closed` and `landed` events and limit holds of the last 22 days per report, health pass and brief.

### Complexity

O(turns) per forecast with at most one reading sample per window instance; the replay is hours of a hit's window times that, for the few hits of the span.

### Resource bounds

The `turn` event gains six small fields; one `tokens_day` event a day.

### Recursion and re-entry

n/a: no forecast is stored, so a replay reads no forecast of its own.

### Failure and degraded mode

No sample, no forecast: the report says `no capacity`. Turns with no usage are counted, not guessed.

### Security and tenancy

Counts only; no prompt, command or output is read or kept.

### Public interface

`mix lagrange.loop metrics --tokens [--days N] [--json]`, the `turn` event fields, the `tokens_day` event, three alert keys, one brief line. Additive.

### Observability

The report and the brief line are the observation; the alerts go through `coding-loop/FR-1617`.

### Second and third step

After a day on 178: compare `metrics --tokens` with the hand figures above; then set alert bounds from a week of rows.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:15-50`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3467-3510`,
`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:84-110`.
