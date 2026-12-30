## 1. The forecast (`coding-loop/FR-934`, `FR-935`)

- [x] 1.1 Write `coding-loop/FR-934/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/forecast_test.exs` over plain rows, an order, rates and slots (no store); red on the base, where no forecast exists. Then add `Lagrange.Loop.Forecast` with the list scheduling, the late run, rungs and the critical chain (design D1 to D4). {tokens: 70000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/forecast_test.exs --max-cases 2` green; S1 to S4 red on the base.
  Fault-injection plan: drop the slot check; S1 must fail with `c` starting on day 0. Start a change at the first free slot before its dependency ends; S2 must fail. Use the median rate for the late end; S3 must fail with day 4. Walk the critical chain by start instead of end; S4 must fail.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/forecast.ex -- dropped the slot check
  Caught-by: packages/lagrange_loop/test/lagrange/loop/forecast_test.exs -- S1 "a stream runs no more than its slots" started c on day 0
- [x] 1.2 After 1.1, write `coding-loop/FR-935/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/forecast_unplaced_test.exs`; red until the reasons exist. Then add the unplaced reasons and hold marks (design D5, D6). {tokens: 35000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/forecast_unplaced_test.exs test/lagrange/loop/forecast_test.exs --max-cases 2` green.
  Fault-injection plan: place an unplaceable change at day 0; S1 and S2 must fail on the missing reason. Skip held changes; S3 must fail on `a` having no start.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/forecast.ex -- gave a draft change no reason
  Caught-by: packages/lagrange_loop/test/lagrange/loop/forecast_unplaced_test.exs -- "a draft, a cycle and an empty change are named" read no reason for the draft

## 2. Report and print (`coding-loop/FR-936`)

- [x] 2.1 After 1.2, write `coding-loop/FR-936/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/forecast_report_test.exs` with a temp checkout, a stub rate source and the reporter's `:now` option; red on the base. Then read the watch's order and the turn limit, call the forecast from the reporter on a base change or after an hour, keep `.git/gatehouse/forecast.json`, and add the change fields and the `forecast.repo` subject (design D7, D8). {tokens: 60000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/forecast_report_test.exs test/lagrange/loop/state_reporter_test.exs --max-cases 2` green.
  Fault-injection plan: recompute on every report; S2 must fail on the computation count. Omit `stream` from the change value; S1 must fail.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/forecast_report.ex -- recomputed on every report
  Caught-by: packages/lagrange_loop/test/lagrange/loop/forecast_report_test.exs -- S2 "no recomputation within the hour" saw a second rates read
- [x] 2.2 After 2.1, write `coding-loop/FR-936/S3` first in `packages/lagrange_loop/test/mix/tasks/lagrange_loop_forecast_test.exs`; red on the base, where `forecast` is no verb. Then add the read-only `forecast` verb with `--json`. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/mix/tasks/lagrange_loop_forecast_test.exs --max-cases 2` green.
  Fault-injection plan: let the verb recompute and write the file; S3 must fail on the changed file.
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex -- the verb rewrote the forecast file
  Caught-by: packages/lagrange_loop/test/mix/tasks/lagrange_loop_forecast_test.exs -- S3 "the command prints without writing" saw the file changed

## 3. Gates

- [x] 3.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate forecast-each-change-by-capacity-and-delivery-rate --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
