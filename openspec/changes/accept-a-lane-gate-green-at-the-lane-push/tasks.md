## 1. Record a routed precommit green

- [ ] 1.1 Write `coding-loop/FR-968/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_route_test.exs` over the fake seat of `overload_refused_test.exs` (a `PATH` stub for `ssh`); S1 is red on the base. Then record the verdict in `Gatehouse.HeavyRun.Remote.run/2` and `attached/6` for `precommit` as for `prepush`. Oracle: a recorder that skips the tree compare passes S1 and fails S2. Fault-injection plan: compare the bundle's base tree instead of HEAD's (caught by S2), record on exit 75 (caught by a third case, exit 75 records nothing). {tokens: 40000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_route_test.exs test/gatehouse/overload_refused_test.exs` green, S1 red on the base.

## 2. Ask the seat at the push

- [ ] 2.1 After 1.1, write `coding-loop/FR-969/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_push_test.exs` with a bare `server` remote in a temp dir and a stub seat; S1 is red on the base. Then add `status --tree T` to `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` (its test in `packages/lagrange_host/test/loop_host_lane_gate_test.exs`) and the seat ask to `Gatehouse.OpenSpec.LanePush.verdict/3`. Oracle: a push that trusts any `exit 0` line fails S2 when the tree differs. Fault-injection plan: accept `running` (caught by S2), accept another tree (caught by a tree-U case in S2). {tokens: 50000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/lane_push_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate accept-a-lane-gate-green-at-the-lane-push --strict`, then one 178 lane gate. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
