## 1. The wall time kind

- [x] 1.1 Write `coding-loop/FR-803/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/gate_wall_time_test.exs` from the tail of `6518486f-precommit-5384a55-3.log` cut to its first, result and stop lines (fixture text in the test). S1 and S2 are red on the base, where `Gate.parse/2` ends `:harness`. Then add the stop line and status 124 to `environment/4`, the result-line findings and the cut tail (design D1, D2) in `packages/lagrange_loop/lib/lagrange/loop/gate.ex`, and the `wall_time` ask in `machine/2` of `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (design D3). Fault-injection plan: read status 124 only and not the stop line; S2, whose status is 1 with the stop line printed, stays `:harness` and fails. Second: keep the full tail; S1's ask holds `ExUnit.Server` and fails. {tokens: 35000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test mix test test/lagrange/loop/gate_wall_time_test.exs test/lagrange/loop/gate_wall_time_rerun_test.exs test/lagrange/loop/gate_seat_output_test.exs` 18 passed. On the base S1 to S3 were red (`:harness` or `:seat_output`). `gate_seat_output_test.exs` read the recorded wall time fixture as a seat output; its case moved to `gate_wall_time_test.exs`.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/gate.ex` -- (a) `parse/2` read status 124 only; (b) `stopped/2` kept the full tail.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_wall_time_test.exs` -- (a) `coding-loop/FR-803/S2`, (b) `coding-loop/FR-803/S1` (`ExUnit.Server` in the tail).
- [x] 1.2 After 1.1, write `coding-loop/FR-803/S4` first in `packages/lagrange_loop/test/lagrange/loop/gate_wall_time_rerun_test.exs` with a stub check that prints a seat start line and the stop line. Then make the runner skip the local rerun of `coding-loop/FR-796` for `:wall_time`. Fault-injection plan: route `:wall_time` through the `:seat_output` branch; the stub records a second check and S4 fails. {tokens: 20000}
  Verify: the same three files, 18 passed. The recorded stop is also what `coding-loop/FR-526` reuses on the same tree, until an answer to the change lets the gate run once more; without that the next check of the tree ran the hour again or sent the stop to the coder as a red.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- (a) `run_check/2` took `:wall_time` through the `:seat_output` branch; (b) a reused stop read as an agent red; (c) the answer did not let the gate run again.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_wall_time_rerun_test.exs` -- (a) `coding-loop/FR-803/S4` (a second check), (b) "a turn on the stopped tree meets the recorded stop and not the gate", (c) "an answer lets the stopped gate run once more on the same tree".

## 2. The seat history

- [x] 2.1 Write `testing/FR-1515/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_seat_duration_stop_test.exs` over history rows built in the test. S1 is red on the base. Then count exit 124 rows at their wall seconds in `Gatehouse.HeavyRun.Seat.duration/3` (design D4). Fault-injection plan: count every non-zero exit; S2's exit 1 row moves the median and S2 fails. {tokens: 15000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" MIX_ENV=test mix test test/gatehouse/heavy_seat_duration_stop_test.exs test/gatehouse/heavy_seat_test.exs` 13 passed. S1's own numbers (219 s with and without the two stops) cannot be red on the base, so S1's test adds a third stop, which is: 219 s on the base, 3600 s here.
  Fault-injection: `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex` -- `sample/1` took every non-zero exit.
  Caught-by: `packages/gatehouse/test/gatehouse/heavy_seat_duration_stop_test.exs` -- `testing/FR-1515/S2` read 3000 s.

## 3. Checks

- [ ] 3.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate judge-a-gate-stopped-at-its-wall-time-by-its-stop --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
