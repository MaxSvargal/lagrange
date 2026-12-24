## 1. The router (`deployment/FR-2236`)

- [ ] 1.1 Write `deployment/FR-2236/S1` and `S2` (a `stream_data` property) in `packages/lagrange_host/test/mix_route_test.exs`; then add the pure `LagrangeHost.MixRoute.decide/1` with the facts and placement structs and the escript entry `LagrangeHost.MixRoute.CLI`. {tokens: 35000} {tier: standard}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/mix_route.ex -- admit `here_fallback` at `busy <= ceiling`; give a read-only `lagrange.loop` task a slot.
  Caught-by: packages/lagrange_host/test/mix_route_test.exs -- `deployment/FR-2236/S1` (the heavy run is placed here) and `deployment/FR-2236/S2` (a placement naming a slot).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/mix_route_test.exs` green.
- [ ] 1.2 Write `deployment/FR-2236/S4` in `packages/lagrange_host/test/loop_host_mix_test.exs`; then reduce `lagrange-mix` to fact gathering, the bundle transport and executing the router's placement, delete its routing branches and header spec, and build and install `lagrange-mix-route` in the loop_host role's `nobuild.yml`. {after: 1.1} {tokens: 40000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- run the real mix here when the router is missing.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- `deployment/FR-2236/S4` (the stand-in mix ran).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_mix_test.exs test/loop_host_mix_local_test.exs` green with no existing test edited (`deployment/FR-2236/S3`).
- [ ] 1.3 {no-behavior: a measurement} Time 100 calls of `lagrange-mix-route` with a recorded fact file on 217 and record p50 and p95 in the change's `## Evidence`. Verify p95 is under 300 ms, else write the result into the design's risks and stop for the orchestrator. {after: 1.2} {tokens: 5000} {tier: standard}

## 2. Gates and the hosts

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate decide-the-loop-host-mix-route-in-elixir --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000} {tier: standard}
- [ ] 2.2 {needs: person} {no-behavior: a converge} After landing, converge the loop hosts' `loop_mix` tag. Verify `lagrange-mix-route` is installed beside `lagrange-mix` on 217 and a `mix lagrange.loop status` there answers. {after: 1.2} {tokens: 3000} {tier: standard}
