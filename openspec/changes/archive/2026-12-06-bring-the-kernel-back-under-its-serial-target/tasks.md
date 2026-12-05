## 1. Back to the target

- [x] 1.1 Turn `packages/lagrange_kernel/test/lagrange/tenancy/content_offboarding_test.exs` to `async: true` and drop its `# Sync:` line. Verify: `mix test test/lagrange/tenancy/content_offboarding_test.exs --repeat-until-failure 5` in packages/lagrange_kernel passes, run beside the rest of the tenancy tests.
- [x] 1.2 Turn at least four more kernel serial modules to `async: true` from the candidates in the proposal, each through a seam that keeps every assertion. Record each module and its seam in a `Decision:` line. Verify: `Gatehouse.Tests.SuiteChecks.counts/1` reads `packages/lagrange_kernel` at 61 or less, and each converted module passes 5 seeded runs beside the package suite.
  Decision: `platform/verify_test.exs` and `platform/invariant_sink_boot_check_test.exs` set `product:` through `with_config`, so `Declaration.load!/0` builds per read and writes no persistent term; `tenancy/telemetry_test.exs` listens through the test kit's `listen/1` and `assert_event/2`, which see only the test's own processes, in place of a global `:telemetry.attach_many`.
- [x] 1.3 Verify `mix test ops/test/serial_targets_test.exs` passes at the repository root. {no-behavior: gate run; no logic}
  Decision: with 1.1 and the three modules of 1.2 the kernel reads 61, the target, so three conversions sufficed; `accounts/organization_creation_test.exs` stays serial (its reconcile and stranded-tenant assertions read database-wide state) and the two Igniter upgrade modules stay serial (no async-safe seam for Igniter's project build).

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate bring-the-kernel-back-under-its-serial-target --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
