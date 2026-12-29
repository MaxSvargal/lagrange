## 1. The no-output item

- [x] 1.1 Write `coding-loop/FR-578/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/no_output_test.exs` over loop and event rows built in the store, with `on_wait` and the clock injected; S1 and S3 are red on the base, where no rule reads task commits. Then add the window count of design D1 and D2 and the keyed item of D3 to `Lagrange.Loop.Watch`, and `output_minutes` to the `health:` section of `Lagrange.Loop.Config`. Oracle: a count of `closed` events without a commit makes S1 open no item; a window that ignores the loop's start time opens an item for S2's 90-minute loop; an item keyed by loop rather than repository opens two items in S1's second tick. {tokens: 70000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/no_output_test.exs test/lagrange/loop/loop_health_test.exs` green, S1 and S3 red on the base.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/no_output.ex:119 -- the window ignored the loop's start (2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/no_output_test.exs:90 -- "a young loop or a recent commit opens nothing" (coding-loop/FR-578/S2), the 90-minute loop warned
  Lane note (2026-12-03, operator mode; the lane ran no check): the count and the item live in `Lagrange.Loop.NoOutput`, called by the watch right after the stall item. A later tick refreshes the open item's reason and figures through `Inbox.revise/4` without a second `on_wait` notice (design D3; test "a later tick refreshes the figures of the open item, said once"). `loop_health_test.exs` "health defaults" asserts the exact `health:` list and needs `output_minutes: 120` added by a person commit (test_integrity).

## 2. Status and the host channel

- [x] 2.1 After 1.1, write `coding-loop/FR-579/S1` first in `packages/lagrange_loop/test/lagrange/loop/status_output_test.exs`, then add the `output:` line and its JSON keys to `Lagrange.Loop.Status` from the count of 1.1. Oracle: a per-hour figure over the last hour instead of the window prints 1.0 and fails S1. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/status_output_test.exs test/lagrange/loop/status_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/no_output.ex:68 -- the per-hour figure taken over the last hour (2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/status_output_test.exs:31 -- "the output line" (coding-loop/FR-579/S1), 1.0/h for 2.0/h
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/no_output.ex:41 -- a `turn` whose `edited` is false counted as an edit (2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/status_output_test.exs:31 -- "the output line" (coding-loop/FR-579/S1), 10 edited turns for 9
  Lane note (2026-12-03, operator mode; the edit hook ran `status_output_test.exs` green, the lane ran nothing else): `edited` on a `turn` event is a boolean, so 1.1's count now reads `edited == true`. The JSON key is `output` with `last_hour`, `per_hour`, `minutes`, `edited`, `starts` and `last_commit_minutes`; `output_minutes: nil` prints no line and `output: nil`.
- [x] 2.2 Write `coding-loop/FR-580/S1` first in `packages/lagrange_loop/test/lagrange/loop/idle_red_alarm_test.exs` with the sender, the busy reader and the clock injected; red on the base, where a run in flight suppresses every item. Then let `Lagrange.Loop.IdleRedAlarm` treat an open `no_output` item as standing while busy, by design D4. Oracle: dropping the idle rule for every item makes the `stall` item send and fails S1. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/idle_red_alarm_test.exs` green with the existing tests of the file unedited.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/idle_red_alarm.ex -- the idle rule dropped for every item sends the `stall` item; the `no_output` item kept under the idle rule sends nothing while a run is in flight
  Caught-by: packages/lagrange_loop/test/lagrange/loop/idle_red_alarm_test.exs -- "a no_output item is sent while runs are in flight, then hourly; a stall item is not"
  Lane note (2026-12-03, operator mode; the edit hook ran `idle_red_alarm_test.exs`, the lane ran nothing else): an orchestrator item of kind `no_output` carries `always: true` in the alarm's standing list, which skips the idle and 15-minute rules and keeps the hourly repeat and the state file. The new test was appended; the file's existing tests are unedited.

## 3. Figures and gates

- [x] 3.1 Before 1.1 lands, count from the loop stores of the RESHER and Lagrange watches on the loop host the hours from 2026-11-12 to 2026-11-19 in which a loop ran and no task commit landed, and the task starts and edited turns in them. Record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the query are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate raise-an-item-when-running-loops-commit-nothing --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
