## 1. Config and root causes

- [x] 1.1 Write `coding-loop/FR-271/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/loop_health_test.exs` over `Watch.decide/2` and one `Watch.tick/2`; red while the reason is the bare "waiting on X" and a failed loop's change drops out. Then add `health:` to `Lagrange.Loop.Config` by design D6, give `dependency_reason` the dependency's own state by D1, and have `ran/2` return the `ended` map that `decide/2` turns into waiting reasons. Verify S1 to S3 and `watch_test.exs`, `watch_orphan_test.exs`, `idle_test.exs`, `models_test.exs`. Fault-injection plan: name only the direct dependency's status, with no chain; S2 fails on the missing "a draft". Oracle: listing every `ran` change as waiting passes S3 and fails a companion case in which a change's only loop converged, which must show no waiting entry. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- blocker/4 never follows a dependency's own open dependencies
  Caught-by: packages/lagrange_loop/test/lagrange/loop/loop_health_test.exs -- a chain names the first cause

## 2. Liveness and failed units

- [x] 2.1 Write `coding-loop/FR-273/S1` to `S3` and `coding-loop/FR-272/S4` (an unreadable unit is not alive) first in `loop_health_test.exs` with fake `systemctl` and `journalctl` scripts on `:path`; red while `alive?/2` reads a failing `systemctl` as alive and the `orphaned` event has no tail. Then have `alive?/2` read a non-zero `systemctl` exit as not alive (D3), read the result and tail and release the claims in `orphans/2` (D4), limit unit-owned orphan runs by `unit_retries` in `ran/2`, and in `exhausted/3` address the unit case to the orchestrator and notify once. Verify S1 to S3 and `watch_unit_test.exs`, `watch_orphan_test.exs`, `claims_test.exs`. Fault-injection plan: keep `@orphan_limit` for unit owners; S2 starts a third loop. Oracle: notifying on every tick passes S2's item assertion and fails its `on_wait`-ran-once count. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- orphan_limit/2 keeps @orphan_limit for unit owners
  Caught-by: packages/lagrange_loop/test/lagrange/loop/loop_health_test.exs -- a second unit failure parks the change with the orchestrator

## 3. Stall and red base

- [x] 3.1 Write `coding-loop/FR-272/S1` to `S5` first in `loop_health_test.exs` with the clock passed as a tick option and an `on_wait` that appends to a file; red with no `stall` item. Then add `Lagrange.Loop.Health.stall/3` by D2 and call it at the end of `Watch.tick/2`, writing the `warning:` line to standard error. Verify S1 to S5 and `idle_test.exs` (the digest is unchanged). Fault-injection plan: count any live loop as progress; S4 opens no item. Oracle: keying the item by tick time instead of `since` passes S1 and fails S2's single-item assertion. {tokens: 35000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health.ex -- idle?/1 ignores the live loops
  Caught-by: packages/lagrange_loop/test/lagrange/loop/loop_health_test.exs -- a long gate in a live unit is not a stall
- [x] 3.2 Write `coding-loop/FR-274/S1` to `S3` first in `loop_health_test.exs` with a bare repository holding `lagrange-green-failed` as `origin`; red with no `base_red` event. Then add `Lagrange.Loop.Health.red/3` by D5 and call it from `Watch.tick/2` before the stall, so the stall item can name the red base. Verify S1 to S3 and `status_test.exs`. Fault-injection plan: count red time from the marker's mtime; S1, whose marker is rewritten, opens the item early. Oracle: recording `base_red` on every red tick passes S2 and fails S1's one-event count. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health.ex -- red/3 records base_red on every red tick
  Caught-by: packages/lagrange_loop/test/lagrange/loop/loop_health_test.exs -- red under the threshold opens nothing

## 4. Metrics and interventions

- [x] 4.1 Write `coding-loop/FR-275/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/loop_metrics_test.exs` over rows created with set `inserted_at` and `closed_at`, and the `resume` command; red with no `metrics` command. Then add `Status.health_metrics/3` and the `metrics` clause with `--days` and `--json` by D7, the `intervention` events by D8, and the usage lines in the moduledoc and the usage error. Verify S1 to S3 and `status_metrics_test.exs`. Fault-injection plan: attribute a period wholly to its start day; S2 shows 2.0 and 0.0. Oracle: counting every `orphaned` event as a failed unit passes S1 and fails a case with one process-owned orphan, which shows 0 failed units. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/status.ex -- hours/3 does not clip a period at the day's end
  Caught-by: packages/lagrange_loop/test/lagrange/loop/loop_metrics_test.exs -- a period over midnight is split

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate say-why-the-loop-stalls --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
