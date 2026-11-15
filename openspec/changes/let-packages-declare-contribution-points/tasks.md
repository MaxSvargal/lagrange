## 1. Point and contribution

- [ ] 1.1 Write `platform/FR-258/S1` and `platform/FR-258/S2` first in `packages/lagrange_resource/test/lagrange/contribution_test.exs`; red while no module exists. Then add `Lagrange.Contribution.Point`, `Lagrange.Contribution` and `Lagrange.Contribution.for/1` collecting from loaded applications and cached by the loaded set. Verify S1, S2, run the package-edge check, and record the scan time as `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 50000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/contribution.ex -- order by module name only and ignore `order:`
  Caught-by: packages/lagrange_resource/test/lagrange/contribution_test.exs -- the order-1 module comes before the order-2 module

## 2. The checks

- [ ] 2.1.1 Write `platform/FR-259/S1` first in `packages/lagrange_resource/test/lagrange/contribution_check_test.exs`; red while a contribution with a missing callback compiles. Then add the `@after_compile` behaviour check in `lagrange_resource`, failing the build with the missing callbacks named. Verify S1. {tokens: 20000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/contribution.ex -- skip the callback check when the behaviour has optional callbacks
  Caught-by: packages/lagrange_resource/test/lagrange/contribution_check_test.exs -- a contribution with no `send/2` fails the build
- [ ] 2.1.2 After 2.1.1, write `platform/FR-259/S2` first in `packages/lagrange_kernel/test/lagrange/contribution_boot_test.exs`; red while a contribution to an unknown point boots. Then add a boot check in the kernel extension's `boot_checks/0` that stops the boot naming the module and the point no loaded application declares. Verify S2 and that S1 still passes. {tokens: 20000}
  Fault-injection: the kernel extension's `boot_checks/0` -- leave the contribution check out of the list
  Caught-by: packages/lagrange_kernel/test/lagrange/contribution_boot_test.exs -- a contribution to `:ghost` stops the boot naming the module and `:ghost`

## 3. The inventory

- [ ] 3.1 Write `platform/FR-260/S1` and `platform/FR-260/S2` first in `packages/lagrange_kernel/test/mix/tasks/lagrange.contributions_test.exs`; red while the task does not exist. Then add `mix lagrange.contributions` with `--check`. Verify S1, S2. {tokens: 30000}
  Fault-injection: packages/lagrange_kernel/lib/mix/tasks/lagrange.contributions.ex -- `--check` exits zero on a repeated point name
  Caught-by: packages/lagrange_kernel/test/mix/tasks/lagrange.contributions_test.exs -- two points named `:channel` exit non-zero

## 4. Gates

- [ ] 4.1.1 Run `mix precommit` and fix what it reports in this change's files. Verify it exits 0. {tokens: 10000}
- [ ] 4.1.2 After 4.1.1, run `openspec validate let-packages-declare-contribution-points --strict` and `mix gatehouse.openspec.check`. Verify each exits 0. {tokens: 5000}
