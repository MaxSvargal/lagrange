## 1. Behaviour (`coding-loop/FR-10324` to `coding-loop/FR-10329`)

- [x] 1.1 Write `coding-loop/FR-10324/S1`, `S2` and `coding-loop/FR-10325/S1` in `packages/lagrange_loop/test/lagrange/loop/watch_tick_steps_test.exs`, then run each tick step through `Watch.step/4`, each health check through `HealthPass.check/3`, stamp liveness only for a complete tick, settle any train outcome and rescue any settings error (design D1-D3, D8). {tokens: 60000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/watch_tick_steps_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the old `ticked/3` with no step wrapper (origin/main 374fa16219)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_tick_steps_test.exs -- "each step raising alone leaves the others running and the tick unstamped"
- [x] 1.5 Keep the items of a check that raised open until that check runs again (SCR-002, `coding-loop/FR-10325/S1`): each finding names its check, the item keeps the name, and a pass closes an item only when its check answered. {tokens: 10000} {tier: standard}
  Verify: `packages/lagrange_loop/test/lagrange/loop/watch_tick_steps_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- the `answered?/2` filter of `resolved` removed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_tick_steps_test.exs -- "a pass whose check raises keeps the items that check opened"
- [x] 1.2 Write `coding-loop/FR-10326/S1`..`S3` and `coding-loop/FR-10327/S1`, `S2` in `hold_expiry_test.exs`, `hold_lifters_scan_test.exs` and `watch_liveness_property_test.exs`, then require `Hold.until` with `Hold.Bound` and its migration, write the reset of a limit hold into `until`, and add the watch step `HoldExpiry.tick/2` (design D4, D5). {tokens: 50000} {tier: standard}
  Verify: the three files green on a seat.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex -- `latest/1` parsing the `lifts` text (`{:ok, at, _} = DateTime.from_iso8601(...)`)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/hold_expiry_test.exs -- "a limit hold whose lifts names no time never raises in a turn"
- [x] 1.3 Write `coding-loop/FR-10328/S1` in `delivery_limit_wait_test.exs`, then map a limit or egress refusal during a delivery to a wait (design D6). {tokens: 20000} {tier: standard}
  Verify: the file green on a seat.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the answer clause of `coder_turn` returning `{:undelivered, text}` for a limit refusal
  Caught-by: packages/lagrange_loop/test/lagrange/loop/delivery_limit_wait_test.exs -- "an answer refused by a limit is kept through every retry"
- [x] 1.4 Write `coding-loop/FR-10329/S1`, `S2` in `watch_reap_test.exs`, then reap by host, boot and the loop's live key (design D7). {tokens: 15000} {tier: standard}
  Verify: the file green on a seat.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/reap.ex -- `gone/2` returning `nil` for any other host (`data["host"] != host() -> nil`)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_reap_test.exs -- "a run answered on another host that holds no key of its loop is reaped"

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate give-every-watch-step-and-wait-an-exit --strict`. Verify each exits 0. {tokens: 10000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
