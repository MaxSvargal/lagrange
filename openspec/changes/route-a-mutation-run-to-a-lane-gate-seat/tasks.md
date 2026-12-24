## 1. Routing

- [ ] 1.1 Write `testing/FR-2059/S1` and `S4` first in `packages/gatehouse/test/gatehouse/heavy_route_test.exs` with a fake remote seat; S1 is red on the base, where `Remote.gate/1` returns nil. Then map `mix gatehouse.mutate` in `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex` to a mix gate whose SPEC encodes the ticket's command as `lagrange-mix` encodes one, and send it on the routed bundle. Fault-injection plan: drop the arguments from the SPEC (caught by S1); route with no remote seat (caught by S4). {tokens: 50000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/heavy_route_test.exs` green.

## 2. The lane gate

- [ ] 2.1 {after: 1.1} Write `testing/FR-2059/S2` and `S3` first in a new `packages/lagrange_host/test/loop_host_lane_gate_mutate_test.exs` on the fixture lane gate of `loop_host_lane_gate_cost_admission_test.exs`; both are red on the base. Then, in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`, admit a mix gate whose decoded command is `gatehouse.mutate` on a heavy seat under the `step:NAME` admission, and name the expected form in the non-base64 refusal. Fault-injection plan: admit it on a light seat (caught by S2); keep the old refusal text (caught by S3). {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_lane_gate_mutate_test.exs test/loop_host_mix_test.exs` green.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate route-a-mutation-run-to-a-lane-gate-seat --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
