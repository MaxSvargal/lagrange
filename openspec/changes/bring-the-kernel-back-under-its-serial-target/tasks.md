## 1. Back to the target

- [ ] 1.1 Turn `packages/lagrange_kernel/test/lagrange/tenancy/content_offboarding_test.exs` to `async: true` and drop its `# Sync:` line. Verify: `mix test test/lagrange/tenancy/content_offboarding_test.exs --repeat-until-failure 5` in packages/lagrange_kernel passes, run beside the rest of the tenancy tests.
- [ ] 1.2 Turn at least four more kernel serial modules to `async: true` from the candidates in the proposal, each through a seam that keeps every assertion. Record each module and its seam in a `Decision:` line. Verify: `Gatehouse.Tests.SuiteChecks.counts/1` reads `packages/lagrange_kernel` at 61 or less, and each converted module passes 5 seeded runs beside the package suite.
- [ ] 1.3 Verify `mix test ops/test/serial_targets_test.exs` passes at the repository root. {no-behavior: gate run; no logic}

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate bring-the-kernel-back-under-its-serial-target --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
