## Why

Owner, 2026-12-06 (translated): "How else to cut token use? How to reuse caches as much as possible? Batch tasks in agents? How well do we forecast the window and how often do we run out? Improve the metrics, install them." Approved for implementation the same day: "I approve everything, implement it."

The orchestrator measured 24 hours of lane transcripts on 178 by hand (design.md, Evidence): 2462 API calls, cache read 98.0%, cache write 2.0% (all 1-hour TTL), output 1.40 M, average context per call 90 k. The loop's own turns could not be measured from their transcripts, `mix lagrange.loop status` says `plan: none, weekly_tokens: none, reserve: none`, so no window forecast runs, and the loop journals hold no limit hit in 7 days while accounts were at their 5-hour limit. The `turn` event (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3467`) keeps input, cache creation, cache read and output, but not the number of model calls, the cache write by TTL, the first call's cache figures or the limit readings of the stream; `Lagrange.Loop.LimitHold.observe/2` (`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:89`) keeps only an account's last reading, so no history of resets exists to forecast from.

## What Changes

- **`coding-loop/FR-2106`: each `turn` event records its model calls, cache writes by TTL, its first call's cache read and write, and the limit readings its stream reported.** The stream the runner reads is the source; no transcript is parsed.
- **`coding-loop/FR-2107`: `mix lagrange.loop metrics --tokens [--days N] [--json]`** prints per day, account, role and model the calls and token sums, the cache-read share, the context per call, tokens per closed task and per landed commit, the turns with no usage and the 10 heaviest turns.
- **`coding-loop/FR-2108`: the limit windows of each account**: limit hits per day, minutes held on a limit, a forecast of run-out learned from the account's own hits and readings with no plan set, and that forecast replayed hourly against the hits that happened (forecast error).
- **`coding-loop/FR-2109`: cache affinity and prefix breaks**: the share of a change's warm turns that ran on the account of its previous turn, and each new session whose first call read less of the repository's stable prefix from cache.
- **`coding-loop/FR-2110`: three health findings through the alert path**: an account forecast to run out before its reset while a task runs, a cache-read share under 90% over the last hour, tokens per closed task up 30% day on day.
- **`coding-loop/FR-2111`: installed**: the health pass, which the loop host's timer already runs, records one `tokens_day` row per day, and `brief --orchestrator` shows one token line.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2106` to `coding-loop/FR-2111` (added).

## Non-Goals

- Any cap, hold, deferral or start rule from these figures: metrics measure (owner rule: starts depend on host load only). The forecast is advice, as in `pace-the-loop-to-a-weekly-budget-and-tune-it-live`.
- A configured plan or weekly allowance: the window is learned from what the account reports; `pace-the-loop-to-a-weekly-budget-and-tune-it-live` keeps the calibrated ledger.
- Parsing the agent CLI's session files under `_loop/sessions`: their format is the CLI's and changes; the stream is read already.
- Reading or keeping prompt text: the prefix check reads cache figures only.

## Metric

- Today: the loop's per-turn calls, cache write by TTL and limit readings are not recorded; no forecast without a plan; limit hits per day unknown (0 journal lines in 7 days against a hand-logged hit). Target: `metrics --tokens` answers each of these from the loop database, and the health pass alerts on the three conditions.

## Impact

- New `packages/lagrange_loop/lib/lagrange/loop/tokens.ex` (figures, report, windows, affinity, findings, daily row, brief line).
- `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex` (cache writes by TTL, first call, limit readings), `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`turn` event fields), `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex` (findings and the daily row), `packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex` (brief line), `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` and `packages/lagrange_loop/lib/lagrange/loop/commands.ex` (`metrics --tokens`).
- Tests under `packages/lagrange_loop/test/lagrange/loop/`.
