## 1. Point and contribution

- [ ] 1.1 Write `platform/FR-258/S1` and `platform/FR-258/S2` first in `packages/lagrange_resource/test/lagrange/contribution_test.exs`; red while no module exists. Then add `Lagrange.Contribution.Point`, `Lagrange.Contribution` and `Lagrange.Contribution.for/1` collecting from loaded applications and cached by the loaded set. Verify S1, S2, run the package-edge check, and record the scan time as `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 50000} {tier: standard}
  Fault-injection: packages/lagrange_resource/lib/lagrange/contribution.ex -- order by module name only and ignore `order:`
  Caught-by: packages/lagrange_resource/test/lagrange/contribution_test.exs -- the order-1 module comes before the order-2 module

## 2. The checks

- [ ] 2.1 Write `platform/FR-259/S1` and `platform/FR-259/S2` first in `packages/lagrange_resource/test/lagrange/contribution_check_test.exs` (S1) and `packages/lagrange_kernel/test/lagrange/contribution_boot_test.exs` (S2); red while a contribution with a missing callback compiles and a contribution to an unknown point boots. Then add the `@after_compile` behaviour check in `lagrange_resource` and a boot check in the kernel extension's `boot_checks/0`. Verify S1, S2. {tokens: 40000} {tier: standard}
  Fault-injection: packages/lagrange_resource/lib/lagrange/contribution.ex -- skip the callback check when the behaviour has optional callbacks
  Caught-by: packages/lagrange_resource/test/lagrange/contribution_check_test.exs -- a contribution with no `send/2` fails the build

## 3. The inventory

- [ ] 3.1 Write `platform/FR-260/S1` and `platform/FR-260/S2` first in `packages/lagrange_kernel/test/mix/tasks/lagrange.contributions_test.exs`; red while the task does not exist. Then add `mix lagrange.contributions` with `--check`. Verify S1, S2. {tokens: 30000} {tier: standard}
  Fault-injection: packages/lagrange_kernel/lib/mix/tasks/lagrange.contributions.ex -- `--check` exits zero on a repeated point name
  Caught-by: packages/lagrange_kernel/test/mix/tasks/lagrange.contributions_test.exs -- two points named `:channel` exit non-zero

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate let-packages-declare-contribution-points --strict`; run `mix gatehouse.openspec.check`. {tokens: 15000}
