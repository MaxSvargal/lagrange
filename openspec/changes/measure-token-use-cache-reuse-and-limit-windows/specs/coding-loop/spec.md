## ADDED Requirements

### Requirement: `coding-loop/FR-2106` - each turn records its calls, cache writes by TTL, first call and limit readings

The `turn` event SHALL record, from the `stream-json` events the runner reads, the number of model calls (each call counted once, `coding-loop/FR-376`), the cache-creation tokens split into `cache_write_5m` and `cache_write_1h` by the usage's `cache_creation` TTL map, the first call's cache-read and cache-creation tokens (`first_read`, `first_write`), and each `rate_limit_event` of the turn as a reading of its window, status, utilization and reset.

#### Scenario: a recorded stream's figures {#coding-loop/FR-2106/S1}
- **GIVEN** the recorded stream `channel_additional_context.jsonl` (agent CLI 2.1.280), whose calls write the cache with the 1-hour TTL only, and a `seven_day` `rate_limit_event` added to it
- **WHEN** its turn figures are taken
- **THEN** `calls` is the number of distinct calls, `cache_write_1h` equals the cache-creation sum, `cache_write_5m` is 0, `first_read` and `first_write` are the first call's, and one reading names `seven_day`, its status, utilization and reset; a stream with no TTL map gives 0 for both TTL figures

### Requirement: `coding-loop/FR-2107` - `metrics --tokens` sums the turns per day, account, role and model

`mix lagrange.loop metrics --tokens [--days N] [--json]` SHALL print, over the `turn` events of the last N days (default 1), one row per UTC day, account, role and model with turns, calls, input, cache write by TTL, cache read, output, the cache-read share (cache read over input, cache creation and cache read) and the context per call (over turns that recorded calls); one line per day with the turns that reported no usage, the weighted tokens per `closed` event and per `landed` event of the day; and the 10 turns of most weighted tokens with their change, task, account, calls and peak.

#### Scenario: the day's rows {#coding-loop/FR-2107/S1}
- **GIVEN** turns of two accounts and two roles on one day, one turn with no usage and one older turn without `calls`, two `closed` events and one `landed` event that day
- **WHEN** the report is taken
- **THEN** each account, role and model has one row with its sums, cache-read share and context per call; the day's line names 1 turn with no usage and the weighted tokens divided by 2 and by 1; the top turns are heaviest first

#### Scenario: the command {#coding-loop/FR-2107/S2}
- **GIVEN** recorded turns, holds and closed events in the loop database
- **WHEN** `mix lagrange.loop metrics --tokens --days 2` runs, then with `--json`
- **THEN** it prints the rows, the day lines, the windows, the affinity line and the top turns, and with `--json` one object with `rows`, `days`, `windows`, `affinity`, `breaks` and `top`

### Requirement: `coding-loop/FR-2108` - each account's limit windows: hits, held minutes and a learned forecast with its error

For each account and window (`five_hour` of 5 hours, `seven_day` of 7 days) the report SHALL give the limit hits per day (holds of `coding-loop/FR-013` placed for a refusal), the minutes the account was held on a limit (the union of those holds, clipped to the day), and a run-out forecast that reads no plan: capacity is the median, over the 14 days before, of the weighted tokens from a hit's window start to the hit and, for each window with a reading of utilization at least 0.1, of the weighted tokens from its start to its highest reading divided by that utilization; the forecast at `t` takes used tokens since the window start, the rate of the last hour (`five_hour`) or day (`seven_day`), and gives the run-out time and whether it falls before the reset. The forecast SHALL be replayed at each whole hour of a hit's window before the hit, giving the median absolute error in minutes and the hits with no forecast.

#### Scenario: hits and held minutes {#coding-loop/FR-2108/S1}
- **GIVEN** an account held twice on one day for `rate_limit`, the holds overlapping by 30 minutes, and one hold for a missing sign-in
- **WHEN** the windows are reported
- **THEN** the day has 2 hits on `five_hour` and the held minutes are the union of the two holds; the sign-in hold counts neither

#### Scenario: a forecast with no plan {#coding-loop/FR-2108/S2}
- **GIVEN** an account whose earlier `five_hour` window ended in a hit after 1,000,000 weighted tokens, no plan, and 400,000 tokens used in the current window at 200,000 an hour with the reset 4 hours away
- **WHEN** the forecast is taken
- **THEN** the capacity is 1,000,000, the run-out is 3 hours ahead, before the reset; with no hit and no reading the forecast names no capacity

#### Scenario: the forecast error {#coding-loop/FR-2108/S3}
- **GIVEN** a learned capacity and a window in which the account burns at a steady rate and hits its limit at a known time
- **WHEN** the report replays the forecast
- **THEN** the error is the median absolute minutes between each hourly run-out and the hit, and a hit with no learned capacity before it counts as not forecast

### Requirement: `coding-loop/FR-2109` - cache affinity and prefix breaks

The report SHALL give per day the share of warm turns of a change (a turn of the same change at most one hour before) that ran on the account of that previous turn, and SHALL list as prefix breaks the warm new-session turns (a new session of the same repository on the same account at most one hour before) whose first call read under 0.9 of the repository's prefix, the median `first_read` of its warm new sessions in the period.

#### Scenario: affinity {#coding-loop/FR-2109/S1}
- **GIVEN** a change with four turns: the second on the first's account 10 minutes later, the third on another account 10 minutes after it, the fourth two hours later
- **WHEN** affinity is taken
- **THEN** 2 turns are warm, 1 is affine, the share is 50%

#### Scenario: a prefix break {#coding-loop/FR-2109/S2}
- **GIVEN** four new sessions of one repository on one account within the hour, reading 30,000, 30,000, 30,000 and 8,000 tokens from cache in their first call, and a cold one reading 0
- **WHEN** breaks are taken
- **THEN** the prefix is 30,000 and the one break is the turn that read 8,000; the cold session is no break

### Requirement: `coding-loop/FR-2110` - the health pass alerts on run-out, cache-read share and tokens per task

The health pass SHALL find `tokens:runout:ACCOUNT:WINDOW` when the account's forecast at the pass runs out before its reset while a task run is running; `tokens:cache-read` when the turns of the last hour hold at least 10 calls and their cache-read share is under 0.9; and `tokens:per-task` when the weighted tokens per closed task of the last 24 hours are at least 1.3 times those of the 24 hours before, with at least 3 closed tasks in each. Each is an alert item of `coding-loop/FR-1617`. No finding SHALL hold, defer or refuse a start.

#### Scenario: each alert {#coding-loop/FR-2110/S1}
- **GIVEN** an account forecast to run out before its reset with a running task run, a last hour of 12 calls at 80% cache read, and 3 closed tasks at 1,000,000 tokens each today against 3 at 700,000 yesterday
- **WHEN** the health pass runs
- **THEN** it finds the three keys, each naming its figures

#### Scenario: no alert {#coding-loop/FR-2110/S2}
- **GIVEN** the same run-out with no running task run, 9 calls at 50% cache read, and tokens per closed task up 20%
- **WHEN** the health pass runs
- **THEN** it finds none of the three

### Requirement: `coding-loop/FR-2111` - a daily token row and a token line in the orchestrator brief

The health pass SHALL record one `tokens_day` event for the previous UTC day when the machine has none, holding that day's calls, token classes, cache-read share, context per call, tokens per closed task and per landed commit, limit hits, held minutes, affinity share and prefix breaks. `brief --orchestrator` SHALL show in its "holds and budget" section one token line over the 24 hours before the current whole hour: calls, cache-read share, context per call, tokens per closed task, limit hits and held minutes, and the earliest short forecast or `none`.

#### Scenario: one row a day {#coding-loop/FR-2111/S1}
- **GIVEN** turns of yesterday
- **WHEN** the health pass runs twice today
- **THEN** one `tokens_day` event for yesterday holds its figures

#### Scenario: the brief line {#coding-loop/FR-2111/S2}
- **GIVEN** turns of the last day and the account of `coding-loop/FR-2110/S1` forecast to run out before its reset
- **WHEN** the token line is taken at two times within one hour
- **THEN** both lines are the same and name the calls, the cache-read share and that account's run-out and reset; the brief's body holds the line
