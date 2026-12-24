## 1. Hold by the target's role (target: a check host's main equals the mirror's main after each forward)

- [x] 1.1 Test first: `deployment/FR-1529/S1` to `S3` in `packages/lagrange_host/test/host_fleet_derive_test.exs` (derived `forward_holds` and `LagrangeHost.Fleet.forward_rows/2`) and in `packages/lagrange_host/test/loop_host_check_hosts_test.exs` (`:local_play`, the rendered `post-receive` of a fleet with 130 `:loop` then 178 `:check`, and of a `:loop` target). Then add `forward_holds` and `forward_rows/2` to `packages/lagrange_host/lib/lagrange_host/fleet.ex` and the hold field to `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2` by design D1 and D2. Oracle: on the base S1 finds no `forward_rows/2` and a rendered hold of 1. Verify: `nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test packages/lagrange_host/test/host_fleet_derive_test.exs packages/lagrange_host/test/loop_host_check_hosts_test.exs --include local_play --max-cases 2` green (178 lane gate).
  Fault-injection: `packages/lagrange_host/lib/lagrange_host/fleet.ex` -- set `forward_hold` to `true` for every target; `deployment/FR-1529/S1` sees hold 1 for 178.
  Caught-by: `packages/lagrange_host/test/host_fleet_derive_test.exs` (`deployment/FR-1529/S1`).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2` -- `default(false)` in place of `default(true)`; `deployment/FR-1529/S3` sees hold 0 for a row's own URL.
  Caught-by: `packages/lagrange_host/test/loop_host_check_hosts_test.exs` (`deployment/FR-1529/S3`).
  Verify: built in 623749527d (fleet.ex forward_holds and forward_rows/2, post-receive.j2 hold field, both test files with S1 to S3); not rerun in this lane.

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate forward-current-main-to-a-check-host --strict` and one 178 `lagrange-lane-gate lagrange step:affected`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
