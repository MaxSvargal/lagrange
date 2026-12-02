## 1. Unit properties and `--unit` (`coding-loop/FR-662`)

- [ ] 1.1 Write `coding-loop/FR-662/S1` first in `packages/lagrange_loop/test/lagrange/loop/watch_unit_success_test.exs` with a stub `systemd-run`; red on the base. Then add `SuccessExitStatus` to `Watch.unit/4` and `--unit` to `run` and `answer` (design D1, D2). Verify the new test and `watch_unit_test.exs`. Oracle: dropping `--collect` fails S1. {tokens: 25000}
Verify: partial, open on scr/001 (`answer --unit` contradicts `coding-loop/FR-461`) -- `cd packages/lagrange_loop && MIX_ENV=test mix test test/lagrange/loop/watch_unit_success_test.exs test/lagrange/loop/watch_unit_test.exs`; not run in lane check-docker-before-the-docker-tier (operator mode, the orchestrator runs it). The code and test carry lane unitfix-1125's 4419e42769, where the new file was 0/5 on the base (`--unit` refused by run, no SuccessExitStatus on the watch's units).
Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `systemd_run/5` without `--collect`, and separately without the `SuccessExitStatus` property (measured on 4419e42769, not here).
Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_unit_success_test.exs -- 3 of 5 tests failed for each fault on 4419e42769.

## 2. Collection and the count

- [ ] 2.1 Write `coding-loop/FR-662/S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_collect_units_test.exs` with a stub `systemctl`; red on the base. Then add the collection pass and the `unit_ended` event (design D3), and count from it in `Lagrange.Loop.Status` (design D4). Verify the file and the status tests. Oracle: resetting a unit with a live pid fails S3. {tokens: 35000}
Verify: `cd packages/lagrange_loop && MIX_ENV=test mix test test/lagrange/loop/watch_collect_units_test.exs` -- 3 passed, 1/3 on the base (no `unit_ended` record, an orphaned unit that exited 12 counted as failed); the 28 test files that read `Status` or `health_metrics`, `loop_metrics_test.exs` among them -- 135 passed.
Fault-injection: packages/lagrange_loop/lib/lagrange/loop/units.ex -- `collect/2` without the `MainPID` 0 filter, so a unit with a live process is recorded and reset.
Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_collect_units_test.exs:92 -- "a failed-listed unit whose main pid is live is left alone" failed on `assert resets(bin) == []`.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate collect-ended-loop-units-and-count-only-real-failures --strict`. Verify each exits 0. {tokens: 10000}
Verify: on the tree after `0459737` -- `MIX_ENV=test mix gatehouse.openspec.ids` exit 0, "id collisions: 0"; `MIX_ENV=test mix gatehouse.openspec.check` exit 0, "openspec: clean", with advisories only outside this change (unreserved ids of `watch-the-products-running-on-the-platform`, the Decision lines of `connect-an-organization-to-outside-providers/scr/001`); `openspec validate collect-ended-loop-units-and-count-only-real-failures --strict` exit 0; `mix precommit` green on the commit's tree through `task_commit`.
