## 1. Two rollback targets

- [x] 1.1 Write `deployment/FR-428/S1` and `S2` first in `packages/lagrange_host/test/release_rollback_depth_test.exs`, driving `release.sh activate`, `rollback` and `prune` against a temp layout with stubbed `systemctl` and health. Then add `previous-2` to `release.sh` (cutover shifts both links, rollback steps back one, prune pins it, a failed in-place restart restores both), name it in `lagrange-status`, and reword the `host.deploy` warning of `deployment/FR-200/S2`.
  Verify: `cd packages/lagrange_host && mix test test/release_rollback_depth_test.exs test/lagrange_status_test.exs test/host_report_test.exs test/release_probe_test.exs` (23 tests green).
  Fault-injection: packages/lagrange_host/priv/bin/release.sh -- rollback repointed `previous` at the release it left, as before
  Caught-by: packages/lagrange_host/test/release_rollback_depth_test.exs:84 -- "two rollbacks reach the release two deploys back, and a third is refused"
- [x] 1.2 After 1.1, deploy Axonn with the new pin and read `previous` and `previous-2` in `lagrange-status` on its host. {no-behavior: reading the converged host} {tier: standard} {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
