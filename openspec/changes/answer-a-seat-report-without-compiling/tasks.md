## 1. A tie goes remote (`testing/FR-1516`)

- [x] 1.1 Change the `Enum.min_by` key in `Gatehouse.HeavyRun.Route.decide/4` to `{finish, where == :local, -free(report)}`, update its moduledoc, and rewrite the tie test at `heavy_route_test.exs:164` to `testing/FR-1516/S1` and add S2. Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_route_test.exs test/gatehouse/gate_slot_heavy_route_test.exs`. Oracle: S1 fails with the old key. {tokens: 30000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_route_test.exs test/gatehouse/gate_slot_heavy_route_test.exs`, 14 passed.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/route.ex -- the sort key back to `where != :local`
  Caught-by: packages/gatehouse/test/gatehouse/heavy_route_test.exs:169 -- "a tie goes to the remote seat, and an overloaded seat loses to one under its ceiling" (13 of 14 passed on the old key)
  Verify run 2026-11-24: the two files and `gates_overload_test.exs`, `heavy_pull_test.exs`, `lane_gate_keepalive_test.exs`, 26 passed.

## 2. The converge makes the stores (`deployment/FR-568`)

- [x] 2.1 Add a loop over the six store names after the `.passes` task in `roles/loop_host/tasks/lane_gate.yml` and in `prepush.yml`, and `test/loop_host_lane_gate_stores_test.exs` rendering as `loop_host_lane_gate_warm_test.exs` does, with a pre-made empty `.passes`. Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_stores_test.exs test/loop_host_prepush_test.exs`. Oracle: without the loop S1 fails on the missing directories. {tokens: 40000}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_stores_test.exs test/loop_host_lane_gate_test.exs test/loop_host_lane_gate_env_test.exs`, 20 passed; `test/loop_host_prepush_test.exs` fails in its `setup_all` on the base too (41 invalid), so it is not a signal here.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/lane_gate.yml and prepush.yml -- the store loop emptied
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_stores_test.exs:91 -- "the converge makes the six stores of a bare passes directory, twice" (`gate.passes/passes missing` for `lane_gate.yml`, `demo.passes/passes missing` for `prepush.yml`)
  Verify run 2026-11-24 in a container (130.17.17.61 is a converged host, where `LocalPlay` refuses): the three files, 20 of 21 passed; the one red, `loop_host_lane_gate_env_test.exs:130`, is the entry's own load refusal on the loaded host ("0 idle cores of 16 ... load 64.36", exit 75), not this change. On the base the stores test fails on `demo.passes/passes missing`.

## 3. The seat report answers without mix (`deployment/FR-567`)

- [x] 3.1 Add the `elixir -pa` branch of design D1 to the `heavy` verb of `roles/loop_host/files/lagrange-lane-gate`, and S1 and S2 to `loop_host_lane_gate_warm_test.exs` with a stub `elixir`. Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_warm_test.exs test/loop_host_lane_gate_test.exs`. Oracle: S1 fails with the branch removed, because the stub `mix` fails. {tokens: 40000}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_warm_test.exs test/loop_host_lane_gate_test.exs`, green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the ebin test made false, so the report takes the `mix` path
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_warm_test.exs:168 -- "a built clone answers the seat report without a mix call" (`** (Mix) refused by the stub`, exit 1)
  Verify run 2026-11-24 in a container (130.17.17.61 is a converged host): the two files, 22 passed.

## 4. Gates

- [x] 4.1 Run `mix precommit` and fix what it reports. Verify: it exits 0. {no-behavior: gate runs} {tokens: 10000}
  Verify: `mix precommit` exits 0 after the citation fix.
  Verify run 2026-11-24: `lagrange-lane-gate lagrange precommit` on 178 at eb53ce65f, "precommit: green on base main at 8712d72ee", exit 0; `shellcheck`, `ansible_lint`, `role_render` ok; nothing to fix.

## 5. Adoption

- [ ] 5.1 Converge the CI host and read `lagrange-lane-gate lagrange heavy seat` on a stale clone. {no-behavior: a person step} Verify: it answers in under 20 s with the build stale, and a Mac `mix prepush` routes to `loop@217.194.148.240`. {tokens: 5000}
