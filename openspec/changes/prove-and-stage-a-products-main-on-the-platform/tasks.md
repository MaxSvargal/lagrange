## 1. Seats per repository

- [x] 1.1 Write `deployment/FR-360/S1` and `S2` first in `packages/lagrange_host/test/loop_host_prepush_repos_test.exs`, rendering the role's templates for an account with two `prepush: true` rows and driving `lagrange-prepush` with a stubbed `mix`; S1 is red on the base, where only the first row gets settings. Then render settings and seats per row (design D1) and run the row's `assets:` steps at run start. Verify S1, S2 and `loop_host_prepush_test.exs`. Oracle: keeping `| first` passes the Lagrange half of S1 and fails RESHER's.
  - Verified: `loop_host_prepush_repos_test.exs` (5 tests) and `loop_host_prepush_test.exs` pass, 36 of 36 (2026-11-13).
  - Fault-injection: the base role (one `| first` row) / Caught-by: S1 and S2, red on the base before the change (3 of 5 failed).
  - The `assets:` steps are inlined in `lagrange-prepush` (`PREPUSH_ASSETS`); `prepare-a-products-browser-tier-on-a-loop-host` is not on this base, see the hand-back.
- [x] 1.2 After 1.1, write `deployment/FR-361/S1` and `S2` first in `packages/lagrange_host/test/loop_host_prepush_queue_test.exs` with a fake queue and a fake gate wrapper; S1 is red on the base, where a busy host refuses. Then enqueue, wrap and write the verdict row (design D2, D3). Verify S1 and S2. Oracle: calling the product alias directly records no pass in S1.
  - Verified: `loop_host_prepush_queue_test.exs` S1 and S2 pass; with the repos and old prepush tests 38 of 38 (2026-11-13).
  - Fault-injection: `lagrange-prepush` runs the alias without the gate wrapper (`if false` for the wrapper) / Caught-by: S1 and S2 (0 of 2 passed).
  - Queue mode is on only when `lagrange_loop_prepush_queue` is set (`PREPUSH_QUEUE`); SCR-001 makes `deployment/FR-256` and `FR-317` refuse a busy start only on a host with no queue configured (`specs/loop-host/spec.md`).
- [x] 1.3 After 1.2, make the `systemd-run` calls of the loop_host scripts pass `--expand-environment=no`, because systemd 254 and later expands `${...}` in the arguments of a transient unit and empties every braced expansion of the inline script, so `lagrange-prepush` never wrote its `.verdict` and `.run` files (`deployment/FR-361`). Verify `packages/lagrange_host/test/systemd_run_no_expand_test.exs`.
  - Verified: `systemd_run_no_expand_test.exs` 3 of 3 (2026-11-14).
  - Fault-injection: the flag removed from the `systemd-run` call of `lagrange-prepush` / Caught-by: `no systemd-run call with a braced expansion lacks --expand-environment=no` (2 of 3 passed).
- [x] 1.4 After 1.3, make the loop checkout's setup due also when the converge moved the checkout onto another commit: the stamp of `loop_host/tasks/repo.yml` records the checkout's HEAD beside the lock file and profile hashes (`deployment/FR-264`, design D7), because a move onto a main that adds a migration under the same lock file left the loop database unmigrated. Verify `packages/lagrange_host/test/loop_setup_on_move_test.exs`.
  - Verified: `loop_setup_on_move_test.exs` 2 of 2 (2026-11-14).
  - Fault-injection: the HEAD part of the state line and the stamp replaced by a constant / Caught-by: `a move to another commit under the same lock and profile differs from the stamp` (1 of 2 passed).
- [x] 1.5 After 1.4, make a queued prepush hold one heavy seat, the queue's (`deployment/FR-361/S1`): `lagrange-prepush` enqueues with `GATEHOUSE_HEAVY_RUNS` from `PREPUSH_HEAVY_RUNS`, and an admitted run passes the queue's `GATEHOUSE_HEAVY_RUN` token (and `GATEHOUSE_HEAVY_PORT` when set) into its unit, because a `systemd-run` unit does not inherit the caller's environment, so `mix gatehouse.run prepush` in the unit took a second seat beside the one the queue held. Verify `packages/lagrange_host/test/loop_host_prepush_queue_test.exs`.
  - Verified: `loop_host_prepush_queue_test.exs`, `loop_host_prepush_test.exs`, `loop_host_prepush_repos_test.exs` and `systemd_run_no_expand_test.exs` pass (2026-11-14).
  - Fault-injection: the base script (no token into the unit, no seat count at enqueue) / Caught-by: `a queued run holds one heavy seat: the queue's, counted from the account's heavy runs` (red on the base: `enqueue seats=unset`, `mix seat=none`).

## 2. Stage from the verdict

- [x] 2.1 After 1.2, write `coding-loop/FR-361/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/staging_from_verdict_test.exs` with a fake deploy command; S1 is red on the base, where an unwatched row is never staged. Then add the stream entry of design D4 and D5. Verify S1 to S3 and the existing staging tests. Oracle: keying the deploy by row id deploys twice when the tick and the row both fire.
  - Verified: `staging_from_verdict_test.exs` S1 to S3 (7 tests) and `staging_test.exs` pass, 28 of 28 (2026-11-13).
  - Fault-injection: `Staging.from_verdict/3` without the already-staged check / Caught-by: S1 (a second green row of the same commit deployed again).
  - Entry point: `Lagrange.Loop.Staging.from_verdict(root, row, opts)`; the reactor of `act-on-every-red-verdict-at-once` is not on this base and calls it for each green `prepush` row (see the hand-back).
- [ ] 2.2 After 2.1, set the RESHER row's deploy command and `prepush: true` on staging, converge, and record under this task the first automatic RESHER staging deploy with its commit and duration, `MEASURED <date>`. {no-behavior: host configuration and a measurement} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate prove-and-stage-a-products-main-on-the-platform --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
