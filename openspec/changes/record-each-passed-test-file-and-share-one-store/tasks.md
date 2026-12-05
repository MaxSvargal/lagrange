## 1. Record each finished file (`testing/FR-2045`)

- [x] 1.1 Record a done file's pass from the recorder's flush tick, forget a run-recorded pass that later fails before misses are computed, and add `Gatehouse.Tests.Store.forget/2`. Tests `testing/FR-2045/S1` to `S3` in `packages/gatehouse/test/gatehouse/tests/recorder_incremental_test.exs`. {tokens: 40000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/tests/recorder_incremental_test.exs` green.
  Fault-injection: record without the `defmodule` count guard; forget run-recorded passes after misses are computed; never record from the flush tick.
  Caught-by: S3 (guard); S2 "loses it", the misses file (order); S1 and S2 (flush), each red on 2026-12-05.

## 2. One store per repository (`deployment/FR-263`)

- [x] 2.1 Add `lagrange-pass-links`, call it from `lagrange-prepush` and `lagrange-lane-gate`, install it beside them and run it on each loop checkout in `tasks/repo.yml`. Tests `deployment/FR-263/S1` to `S5` in `packages/lagrange_host/test/loop_host_prepush_test.exs` and `loop_host_pass_links_test.exs`. {tokens: 40000}
  Verify: `mix test packages/lagrange_host/test/loop_host_pass_links_test.exs` green, and the FR-263 describe with `--include local_play`.
  Fault-injection: leave the shared directory's setting-named entries unlinked; use a fixed `gatehouse-test` prefix; skip the merge.
  Caught-by: S4 and S5 (unlinked); S4 (prefix); S4 and S5 (merge), each red on 2026-12-05. The FR-263 and FR-545 converge tests: 47 passed.

## 3. Gates

- [x] 3.1 Run `mix precommit` and `mix openspec.check`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
