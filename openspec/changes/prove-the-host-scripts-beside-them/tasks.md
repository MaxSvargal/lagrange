## 1. The deploy and sudoers oracles

- [ ] 1.1 Write `deployment/FR-1514/S1` to `S4` in `packages/lagrange_host/test/hand_deploy_test.exs` over a fixture `demo` product. Verify with `mix test test/hand_deploy_test.exs`. Oracle: sending a dirty tree, or sending after a failed converge, fails the test.
- [ ] 1.2 Write `deployment/FR-1515/S1` to `S3` in `packages/lagrange_host/test/cutover_unit_operations_test.exs`. Verify with `mix test test/cutover_unit_operations_test.exs --include local_play`. Oracle: a wildcard in a root unit operation fails S1.
- [ ] 1.3 Write `deployment/FR-1516/S1` in `packages/lagrange_host/test/installed_deploy_action_test.exs`. Verify with `mix test test/installed_deploy_action_test.exs`. Oracle: a host command naming the checkout's script fails it.

## 2. The launch limit

- [ ] 2.1 Key the four describes of `packages/lagrange_hosting/test/lagrange/hosting/beam/launch_limit_test.exs` with `sandbox/FR-343/S1` to `S4`. Verify with `mix test test/lagrange/hosting/beam/launch_limit_test.exs`. Oracle: a limit counted from the answer rather than the placement fails S4.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate prove-the-host-scripts-beside-them --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
