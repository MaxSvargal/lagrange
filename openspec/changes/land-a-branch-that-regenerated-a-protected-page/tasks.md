# Tasks

- [ ] 1.1 A landing judges a branch with its generated files as `main` has them, and writes them after the guards (`landing/FR-017`; `Gatehouse.Landing.guards/4`, `Gatehouse.MergeDrivers.put_back/3`, `Gatehouse.MergeDrivers.Generated`, `Ops.Ship`). Verify: `mix test packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs packages/gatehouse/test/gatehouse/merge_drivers_test.exs ops/test/land_test.exs` {tier: deep}
  Fault-injection plan: judge the range as the branch left it (caught by S1 and S2); read no text outside a region (caught by S2); let the driver keep the base's whole file (caught by S2 and S3).
- [ ] 1.2 `mix lagrange.ship` pushes past the push hook and runs its tree check itself (`coding-loop/FR-256`; `Ops.Ship`). Verify: `mix test ops/test/land_test.exs` {tier: standard}
  Fault-injection plan: push without `--no-verify`; answer a red tree check with green (both caught by the test of a refusing hook).
