## 1. The deploy and sudoers oracles

- [x] 1.1 Write `deployment/FR-1514/S1` to `S4` in `packages/lagrange_host/test/hand_deploy_test.exs` over a fixture `demo` product. Verified with `mix test test/hand_deploy_test.exs`: 5 passed.
  Fault-injection: packages/lagrange_host/priv/bin/deploy.sh -- replaced the changed-tree check `[ -z "$changed" ] ||` with `true ||`
  Caught-by: packages/lagrange_host/test/hand_deploy_test.exs -- "a changed tree is refused with its files named and nothing is run"
- [x] 1.2 Write `deployment/FR-1515/S1` to `S3` in `packages/lagrange_host/test/cutover_unit_operations_test.exs`. Verified with `mix test test/cutover_unit_operations_test.exs --include local_play`: 3 passed.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/accounts/templates/cutover.sudoers.j2 -- changed `reload caddy.service` to `reload *`
  Caught-by: packages/lagrange_host/test/cutover_unit_operations_test.exs -- "the root unit operations are exactly the release script's, with no wildcard"
- [x] 1.3 Write `deployment/FR-1516/S1` in `packages/lagrange_host/test/installed_deploy_action_test.exs`. Verified with `mix test test/installed_deploy_action_test.exs`: 1 passed.
  Fault-injection: packages/lagrange_host/lib/lagrange_host.ex -- host_command named `/opt/<product>/build/deploy.sh` in place of the installed script
  Caught-by: packages/lagrange_host/test/installed_deploy_action_test.exs -- "deploy and rollback run the installed script for the product"

## 2. The launch limit

- [x] 2.1 Key the four describes of `packages/lagrange_hosting/test/lagrange/hosting/beam/launch_limit_test.exs` with `sandbox/FR-343/S1` to `S4`. Verified by `mix gatehouse.affected --since-base`. {no-behavior: renames four describe strings; the behavior and its assertions are unchanged}

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate prove-the-host-scripts-beside-them --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
