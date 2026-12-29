## 1. No deps copy in a turn (`coding-loop/FR-1979`)

- [x] 1.1 Test first: `coding-loop/FR-1979/S1` in `packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs`, the turn's `id -u` answering 0, red on the base (`.fetch` gets a new inode). Then drop the copy loop from the as-user script of `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex`. Verify `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs` green. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex` -- restore `find deps -type f ! -user ... cp -p`; `.fetch` gets a new inode.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs -- (`coding-loop/FR-1979/S1`).

## 2. A seat on the bundle's lock (`deployment/FR-9171`)

- [x] 2.1 Test first: `deployment/FR-9171/S1` in `packages/lagrange_host/test/loop_host_lane_gate_test.exs`, red on the base (seat 1). Then the claim passes of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`. Verify the file green with `deployment/FR-1681/S1`. {tier: standard}
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- drop `on_pin` from `warm_seat`; the claim takes seat 1.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_test.exs -- (`deployment/FR-9171/S1`).

## 3. The test server's socket (`testing/FR-9172`)

- [x] 3.1 Test first: `testing/FR-9172/S1` in `packages/lagrange_test_kit/test/lagrange_test_kit/database_socket_test.exs`, red on the base. Then the mount, the probe through the mounted socket and the `socket` URL parameter in `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex` and `lagrange_test_kit.ex`. Verify with `database_pool_test.exs` and `database_probe_test.exs`; on 178 count `docker-proxy` CPU before and after one `resher` precommit. {tier: standard}
  Fault-injection: `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex` -- drop `mount` from `server_args/5`; S1 finds no `-v`.
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/database_socket_test.exs -- (`testing/FR-9172/S1`).

## 4. A lane-gate run's budget (`deployment/FR-9173`)

- [x] 4.1 Test first: `deployment/FR-9173/S1` in `packages/lagrange_host/test/loop_host_lane_gate_test.exs`, red on the base. Then `templates/lane-gate.env.j2` and the run env of `lagrange-lane-gate`. {tier: standard}
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- give a light gate `LANE_GATE_HEAVY_WEIGHT`; the gate sees 13.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_test.exs -- (`deployment/FR-9173/S1`).

## 5. Gates

- [x] 5.1 Run `mix openspec.check` and one `lagrange-lane-run lagrange precommit`. Verify each exits 0. {no-behavior: gate runs} {tier: gate}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
