## 1. Record each finished file (`testing/FR-2045`)

- [x] 1.1 Record a done file's pass from the recorder's flush tick, forget a run-recorded pass that later fails before misses are computed, and add `Gatehouse.Tests.Store.forget/2`. Tests `testing/FR-2045/S1` to `S3` in `packages/gatehouse/test/gatehouse/tests/recorder_incremental_test.exs`. {tokens: 40000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/tests/recorder_incremental_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/recorder.ex -- record without the `defmodule` count guard; forget run-recorded passes after misses are computed; never record from the flush tick.
  Caught-by: packages/gatehouse/test/gatehouse/tests/recorder_incremental_test.exs -- S3 (guard); S2 "loses it", the misses file (order); S1 and S2 (flush), each red on 2026-12-05.

## 2. One store per repository (`deployment/FR-263`)

- [x] 2.1 Add `lagrange-pass-links`, call it from `lagrange-prepush` and `lagrange-lane-gate`, install it beside them and run it on each loop checkout in `tasks/repo.yml`. Tests `deployment/FR-263/S1` to `S5` in `packages/lagrange_host/test/loop_host_prepush_test.exs` and `loop_host_pass_links_test.exs`. {tokens: 40000}
  Verify: `mix test packages/lagrange_host/test/loop_host_pass_links_test.exs` green, and the FR-263 describe with `--include local_play`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-pass-links -- leave the shared directory's setting-named entries unlinked; use a fixed `gatehouse-test` prefix; skip the merge.
  Caught-by: packages/lagrange_host/test/loop_host_pass_links_test.exs -- S4 and S5 (unlinked); S4 (prefix); S4 and S5 (merge), each red on 2026-12-05. The FR-263 and FR-545 converge tests: 47 passed.
- [x] 2.2 Name the stores from the basename of `tests: [store:]` as `Gatehouse.Tests.Store` does, so a `~/` or absolute store links, and fail with `ln`'s reason when a link cannot be made. Tests `deployment/FR-263/S4` in `packages/lagrange_host/test/loop_host_pass_links_test.exs`. {tokens: 20000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_pass_links_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-pass-links -- take the whole string before `-passes` as the prefix; hide `ln`'s error behind "kept changing".
  Caught-by: packages/lagrange_host/test/loop_host_pass_links_test.exs -- S4 home path and absolute path (prefix, red with "kept changing; not linked" on 2026-12-06); S4 "fails with ln's reason" (error).

## 3. Gates

- [x] 3.1 Run `mix precommit` and `mix openspec.check`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
