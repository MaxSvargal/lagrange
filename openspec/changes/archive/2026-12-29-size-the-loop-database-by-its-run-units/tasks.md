## 1. The limit counts run and answer units

- [x] 1.1 Change `deployment/FR-376/S1` and `deployment/FR-377/S1` first in `packages/lagrange_host/test/loop_connections_test.exs` and `packages/lagrange_host/test/loop_host_roles_test.exs` to the figures of the modified scenarios (104, 424 of 477, 112); both are red on the base, which gives 88. Then add `lagrange_loop_db_answer_units: 4` to the databases role defaults, count `answers` per watching repository in the role's `lagrange_loop_db_conn_limit` and in `LagrangeHost.LoopConnections.budget/2`, name the run and answer units apart in `check/2`, and render the owner row's `answers` in `templates/host_profile.exs.j2`. Oracle: a budget that adds the answer units without multiplying them by the run pool gives 96 for S1 of `deployment/FR-377` and is caught. {tokens: 60000}
  Verify: `cd packages/lagrange_host && mix test test/loop_connections_test.exs test/loop_host_roles_test.exs` green; S2 and S3 of `deployment/FR-376` green unchanged.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/loop_connections.ex -- counted the answer units without the run pool (`turns * run_pool + answers`); the role's limit and the budget read 96
  Caught-by: packages/lagrange_host/test/loop_connections_test.exs -- deployment/FR-376/S1 (owner 96 for 104, budget 405 for 477)
  Verified 2026-11-25: loop_connections_test and loop_host_profile_render_test 9 green; loop_host_roles_test 7 green with `--include local_play` in an own lagrange-molecule-host container (a converged host refuses a local play).

## 2. The watch keeps the share

- [x] 2.1 Write `coding-loop/FR-733/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/delivery_share_test.exs` over runs, decided items and delivery events built in the store, with a stubbed unit starter; S1 is red on the base, which starts all five. Then add `answers` to `Lagrange.Loop.HostProfile` (positive integer, default 4) and cap `Watch.deliveries/3` at `min(room, answers)`, oldest answer first, with the `status` line. Oracle: a cap that counts started deliveries but not the live ones starts two more at the second tick of S1. {tokens: 50000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/delivery_share_test.exs test/host_profile_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- took `share` deliveries a tick without the live ones
  Caught-by: packages/lagrange_loop/test/lagrange/loop/delivery_share_test.exs -- coding-loop/FR-733/S1 ("a burst of answers runs in shares, the oldest first")
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- counted only the open asks, not the unit of a run that closed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/delivery_share_test.exs -- coding-loop/FR-733/S1 ("a delivery whose run closed counts while its unit runs")
  Verified 2026-11-25: delivery_share, watch_deliver, host_profile, limits_memory and status tests 28 green.

## 3. A command waits for a connection

- [x] 3.1 Write `coding-loop/FR-734/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/loop_db_wait_test.exs` with an injected connect function and clock (no real database refusal, no sleep); S1 is red on the base, where the first refusal raises. Then wrap the probe in `with_repo/1` of `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` with the backoff, the lines and exit 75 of `coding-loop/FR-734`. Oracle: a wait that retries every error waits on the authentication error of S3 and is caught. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/loop_db_wait_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/db_wait.ex -- made `full?/1` true for every error, so an authentication error waits
  Caught-by: packages/lagrange_loop/test/lagrange/loop/loop_db_wait_test.exs -- coding-loop/FR-734/S3 ("a wrong password does not wait", "the probe of a real server names its refusal")
  Verified 2026-11-25: loop_db_wait_test 6 green; with service_unit, loop_database_url, host_profile and mcp_server tests 27 green.
- [x] 3.2 After 3.1, write `coding-loop/FR-735/S1` first in `packages/lagrange_loop/test/lagrange/loop/loop_db_wait_test.exs` with a second process holding the migration advisory lock on the test database, then run `setup`'s migration under the wait. Oracle: a setup that waits only on connect refusals fails on the held lock of S1. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/loop_db_wait_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/db_wait.ex -- waited only on connect refusals (`:lock_not_available` left out)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/loop_db_wait_test.exs -- coding-loop/FR-735/S1 ("a migration lock held by another setup")
  Verified 2026-11-25: loop_db_wait_test 6 green. The repository's migration lock is Ecto's default table lock on `schema_migrations`, not an advisory lock, so the second process holds that one.

## 4. Figures and gates

- [x] 4.1 After 1.1, render the role on dev1's rows with `--check` and record the old figure (48, override 160) and the new one in `docs/agents/measurements.md` as `MEASURED <date>`, with the count of live run and answer units read the same hour. Verify: the figures and the command are written under this task. {tokens: 10000} {no-behavior: a measurement} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
  Measured 2026-11-25 11:00 UTC by lane livefix-1125, box left open: old 64 (48 when written), override 160, new 80; 6 run units and 0 answer units live, 21 sessions. Command: `priv/bin/render.sh` of `lagrange_loop_db_conn_limit` over the databases defaults and dev1's live rows. The `--check` converge of the inventory's own rows is the orchestrator's; a lane runs no converge.
- [x] 4.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate size-the-loop-database-by-its-run-units --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
