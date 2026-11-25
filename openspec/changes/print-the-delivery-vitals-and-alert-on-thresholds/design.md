## Context

`Gatehouse.OpenSpec.Metrics` already reads the journal, the base's
first-parent history (`Metrics.History`) and the change metadata into one
context, with helpers for windows, landings, quantiles and flake marks.
The loop mirrors its turns (`loop_turn`), verdicts and outcomes
(`loop_outcome`) into the journal; the heavy run writes `wait` events
with `on: heavy_run` and `ms`; gates write `gate_run` and `gate_step`;
`keep-one-journal-and-one-cause-vocabulary` adds `park` and
`host_verdict`, and `keep-a-debt-ledger-the-gates-fill` adds the ledger
and `debt_total`.

## Goals / Non-Goals

Goals: one fixed set, one command, one daily line, four alerts. Non-goals:
the proposal's.

## Decisions

### D1. The set, each figure's input and rule

`Gatehouse.OpenSpec.Vitals.figures(inputs, window)` is a pure function of
the same inputs as `Metrics.week/2`, plus the debt report.

| group | figure | rule | input |
|---|---|---|---|
| flow | `lead_hours` p50 | per change whose last open task landed in the window: hours from its approval commit to that landing | history `approved`, `ticks`; changes |
| flow | `landings_per_day` | `Metrics.landings/1` in the window over its days | history |
| flow | `near_done`, `near_done_age_days` max | approved, unarchived changes with at least 80% of tasks ticked and one open; age from the newest commit that ticked one of its tasks | changes, history |
| quality | `red_main_minutes` | minutes in the window during which the newest `host_verdict` of a base commit, per gate, is red | `host_verdict` |
| quality | `time_to_green_minutes` p50 | per red interval that closed in the window, its length | `host_verdict` |
| loops | `commits_per_hour` per repository | converged `loop_outcome` events over the window's hours | `loop_outcome` |
| loops | `no_edit_share` | coder `loop_turn` events with `edits` 0 over all coder turns | `loop_turn` |
| loops | `park_share` | `park` events over `park` plus converged `loop_outcome` | `park`, `loop_outcome` |
| gates | `gate_minutes` p50, p95 | `gate_run` seconds | `gate_run` |
| gates | `not_green_share` | `gate_run` with a failed status over all | `gate_run` |
| gates | `flakes` | `flake` plus `step_flake` events | both |
| gates | `overload_reds` | `host_verdict` events with class `host` and cause `load`, plus `gate_step` with status `overload` | both |
| host | `load_per_core` p95, max | `host_load` samples | `host_load` |
| host | `heavy_wait_minutes` p50, p95 | `wait` events with `on: heavy_run` | `wait` |
| debt | `entries`, `cost` per metric, `trend` (now, 7 and 28 days ago) | `Gatehouse.OpenSpec.Debt.Report` | ledger, `debt_total` |

A figure with no input event in the window is `nil` and prints as
`n/a (no KIND)`; zero is printed only when the input exists and counts
zero. A repository is one loop: the journal is a checkout's, and the
observe agent keeps `repo` when it merges machines.

### D2. Three outputs of one map

`mix gatehouse.vitals` prints the groups as six short blocks; `--line`
prints one line of `group.figure=value` pairs in D1's order, the daily
line's shape; `--json` prints the map. `--days N` sets the window;
`--alerts` prints the breaches of D3 instead, one per line, and
`alerts: none`. Every form exits 0.

### D3. Four thresholds, from settings

`Gatehouse.OpenSpec.Vitals.alerts(figures_now, thresholds)` returns
breaches `%{key, text}`:

- `silent:<repo>`: an approved change with an open task exists, the
  repository wrote a `loop_*` event in the last 7 days, and no converged
  `loop_outcome` in the last `silent_hours` (2).
- `load`: the newest `host_load` sample over `load_per_core` (2.0).
- `red_main`: an open red-main interval older than `red_main_minutes`
  (60).
- `near_done`: `near_done` over `near_done_max` (5).

`.gatehouse.exs` `vitals: [alerts: [silent_hours:, load_per_core:,
red_main_minutes:, near_done_max:]]` overrides each. The figures for
alerts use the windows each rule names, not `--days`.

### D4. The steward samples, writes the day and raises breaches

`Lagrange.Loop.Steward.Vitals.tick(ctx)` runs at the end of each
steward pass:

1. Appends one `host_load` event: `load` (the 1-minute load as
   `Gatehouse.HeavyRun.Seat` reads it) and `cores`.
2. On the first pass of a UTC day, appends one `vitals` event whose
   `data` is the `--line` figures of the previous day as numbers, writes
   the `--line` text as one line to `vitals.log` beside the steward's
   decision log, and runs the debt due writer with `--write`.
3. Computes the breaches; sends one alert for each key not in its state
   file, through the same channel as `Lagrange.Loop.IdleRedAlarm` (the
   `LAGRANGE_REACT_ALERT` script), and one `cleared` alert for each key
   in the state that is no longer a breach; nothing else.

Each step's failure is printed and the next runs; a pass never fails on
vitals. The runner's `loop_turn` figures gain `edits`, the count the
turn's event already holds as `edited`, so the no-edit share reads the
journal alone.

### Enforcement

`verification/FR-1378/S4` fails a figure that prints 0 for a missing
input; `coding-loop/FR-648/S2` fails an alarm that repeats a standing
breach.

### Reuse record

- `Gatehouse.OpenSpec.Metrics` (`usable/1`, `landings/1`, `in_window/3`,
  `quantile/2`, `within?/2`) and `Metrics.History`: adopted.
- `mix gatehouse.metrics`: considered as the home and not adopted; its
  window, targets and report are weekly, and a daily line with alerts
  would change its exit and output contract (`verification/FR-1134`).
- `Lagrange.Loop.Status.metrics/4`: not adopted; it reads the loop's
  database, not the journal.
- `Lagrange.Loop.IdleRedAlarm`: its send channel and state file
  adopted; its hourly repeat not adopted (D4).
- `Gatehouse.HeavyRun.Seat` load reader: adopted for `host_load`.
- `Gatehouse.OpenSpec.Debt.Report` and `Due`: adopted for the debt group
  and the daily due run.

## Risks / Trade-offs

- `silent:<repo>` can fire on a loop waiting on a person for all its
  work. Accepted: the owner set zero output in 2 hours as an incident,
  and the alert names the repository so the orchestrator reads its stops.
- The figures read the whole journal file. Accepted at today's size
  (tens of MB); `Gatehouse.Events.compact/2` bounds it.

## Migration Plan

No data moves. Figures whose input kinds appear with the journal change
print `n/a` until those events exist.
