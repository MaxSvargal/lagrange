## 1. Probe (deployment/FR-387)

- [ ] 1.1 Write `deployment/FR-387/S3` first in `packages/lagrange_host/test/loop_serve_test.exs`, then add the `health_path` check to `LagrangeHost.LoopRows.check/1` (D7); verify S3 and the existing loop-row tests; oracle: accepting a path without a leading `/` fails S3. {tier: standard}
- [ ] 1.2 Write S1, S2 and S4 first in `packages/lagrange_host/test/lagrange_serve_script_test.exs` with a fake release whose `/` answers 200 and `/healthz` 500; then add `SERVE_HEALTH_PATH` to `serve.conf.j2` and make `answers()` and a new `--check` mode ask it and accept only 200 (D1, D2); add the `serve.pending` evaluation (S4, a fake release whose `/healthz` answers 200 and whose expression returns 3) and the `pending` check in `LoopRows.check/1`; verify S1, S2, S4; oracle: probing `/` again fails S1, and ignoring `pending` fails S4.

## 2. Repair at converge (deployment/FR-388)

- [ ] 2.1 Add `lagrange-serve ROW --migrate` (shared migrate function, restart, gate `serve-migrate` verdict, shared lock) and write S1 and S3 first in `lagrange_serve_script_test.exs`; verify both; oracle: a migrate that skips the restart fails S1.
- [ ] 2.2 Add the check-then-migrate-then-check tasks to `tasks/serve_row.yml` (D3) and S2 in `loop_serve_test.exs` (a green row runs no migrate); verify S2; run the `loop_serve` Molecule scenario once with a recreated database and a second converge unchanged.

## 3. Watch and alert (deployment/FR-389)

- [ ] 3.1 Add the watch script, unit and timer to the `loop_host` role (D4) and write S1 to S3 first in `packages/lagrange_host/test/lagrange_serve_watch_test.exs` with a fake verdict writer; verify all three; oracle: writing a row on every red probe fails S2.
- [ ] 3.2 Add the `serve-health` observation to `product-alert` and the `LAGRANGE_ALERT_SERVE_ROWS` line to `alerting.env.j2` (D6); extend `test_product_alert.py` with a red `.health` file giving a critical alert after two checks; verify it; oracle: dropping `hold` alerts on a single red minute.

## 4. Docs and gates

- [ ] 4.1 `packages/lagrange_host/usage-rules/hosts.md`: `health_path`, `--check`, `--migrate` and the watch under the serving section. {tier: standard}
- [ ] 4.2 Run `mix precommit`, `openspec validate keep-a-served-staging-database-watched --strict` and `mix gatehouse.openspec.check`; run the drill of the Metric once and record the minutes in the hand-back.
