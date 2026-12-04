## Why

`ops/test/serial_targets_test.exs:18` (`testing/FR-1336/S1`) holds `packages/lagrange_kernel` at 61 serial test modules. The integration branch `orch/integrate-1203` merges five new kernel modules that run `async: false`, and reads 66:

- `lagrange/outbox/receipt_test.exs` (shared_sandbox)
- `lagrange/platform/verify_test.exs` (node_global, `Declaration.load!/0`)
- `lagrange/product/upgrade_line_count_test.exs` (node_global, Igniter)
- `lagrange/tenancy/content_offboarding_test.exs` (app_env)
- `mix/tasks/public_replacements_upgrade_test.exs` (node_global, Igniter)

The integration's `mix prepush` cannot pass while the count is over the target, and raising the target loosens a ratchet, which the person keeps. The kernel goes back to 61 by turning serial modules async.

## What Changes

- `content_offboarding_test.exs` already replaces the lifecycle participants with `LagrangeTestKit.Config.with_config/2`, which is scoped to the test process and its callers. Its `app_env` reason no longer holds: it becomes `async: true` if its tests pass side by side.
- At least four more kernel modules become `async: true`, picked by the seam that frees each (design D5 of `run-the-sync-test-modules-async-and-split-the-long-poles`). Candidates, in this order:
  - the telemetry modules (`tenancy/telemetry_test.exs`, `accounts/organization_creation_test.exs`): each handler matches only the events of the test's own organization or process;
  - the modules serial for `Declaration.load!/0` (`platform/verify_test.exs`, `platform/invariant_sink_boot_check_test.exs`): the boot reads a declaration the test passes in, so the persistent term stays untouched;
  - the Igniter upgrade modules that share one reason: their tests move into fewer modules per area. This is allowed only if every test and assertion moves unchanged.
- A module stays serial when no seam frees it without weakening a test.

## Non-Goals

- Raising the 61 target or editing `ops/test/serial_targets_test.exs`.
- Removing a test or weakening an assertion.
- Speeding up the suite beyond the count.

## Impact

- `packages/lagrange_kernel/test/**` only, plus a test seam in kernel code where D5 needs one.
- `orch/integrate-1203` can land once its prepush reads the kernel at or under 61.
