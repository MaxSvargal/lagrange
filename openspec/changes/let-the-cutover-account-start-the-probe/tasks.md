## 1. Sudoers

- [x] 1.1 Write `deployment/FR-308/S1` first in `packages/lagrange_host/test/cutover_sudoers_test.exs`; it is red on `main`. Then add `start <product>-probe@<slot>.service` to the per-slot operations of `accounts/templates/cutover.sudoers.j2`. Verify with `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/cutover_sudoers_test.exs --include local_play`. Oracle: dropping the probe operation from the template fails S1.
  Fault-injection: dropped the probe operation from cutover.sudoers.j2
  Caught-by: deployment/FR-308/S1

## 2. Drift units under --check

- [x] 2.1 Write `deployment/FR-309/S1` first in `packages/lagrange_host/test/drift_units_check_mode_test.exs`, with a `systemctl` stub that knows no unit; it fails on `main` with "Could not find the requested service demo-drift.timer". Then skip the timer and path enable tasks in `drift/tasks/units.yml` under `--check` when their unit file is absent. Verify with `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/drift_units_check_mode_test.exs --include local_play`. Oracle: dropping the check-mode condition fails S1.
  Fault-injection: dropped the check-mode condition from both enable tasks in drift/tasks/units.yml
  Caught-by: deployment/FR-309/S1

## 3. A product that lists its tenants

- [x] 3.1 Write `deployment/FR-333/S1` first in `packages/lagrange_host/test/product_lists_tenants_test.exs`; it is red on `main`, where a product listing `lagrange_tenants` selects the host play alone and never converges its release. Then select both plays in `LagrangeHost.Inventory.product_plays/3` unless the declaration is a host repo. Verify with `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/product_lists_tenants_test.exs test/host_declaration_test.exs`. Oracle: returning the host play alone for a product with tenants fails S1.
  Fault-injection: returned `{:ok, [:host]}` for every declaration listing lagrange_tenants
  Caught-by: deployment/FR-333/S1

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate let-the-cutover-account-start-the-probe --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
