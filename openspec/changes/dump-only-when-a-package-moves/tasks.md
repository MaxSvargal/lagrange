## 1. The dump gate

- [ ] 1.1 Test first: in `packages/lagrange_host/test/pg_live_cluster_test.exs` add tests for `deployment/FR-384/S1` and `S2` that play `package_dump.yml` with the installed versions equal, newer, older and absent against the pin. Oracle: on the current task the newer case writes a dump and reports `changed` (red); the equal case writes none and the older and absent cases write one each (green). Verify: the new newer-build test fails before 1.2 and passes after. {tier: standard}
- [ ] 1.2 Replace the inequality in the `when` of the dump task in `packages/lagrange_host/priv/ansible/roles/databases/tasks/package_dump.yml` with a per-package `dpkg --compare-versions` read (`changed_when: false`, `check_mode: false`) and "any package moves", by design D1. Verify: `mix test packages/lagrange_host/test/pg_live_cluster_test.exs` passes; `mix precommit` is green. {tier: standard}
  Fault-injection: the `when` reverts to the list inequality; the newer-build test sees a dump file and a `changed` dump step.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` (`deployment/FR-384/S1`).
- [ ] 1.3 Test first: add `deployment/FR-384/S3` to `pg_live_cluster_test.exs` with the server package installed above its pin; then make the install task in `package_dump.yml` (or the role's install task) skip a package at or above its pin and the read-back accept `dpkg --compare-versions INSTALLED ge WANT`, by design D3. Verify: S3 fails before and passes after; S1 and S2 still pass; `mix precommit` is green. Oracle: an exact-equality read-back fails S3. {tier: standard}
  Fault-injection: the read-back reverts to `item.stdout == item.item.want`; S3 sees a failed task.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` (`deployment/FR-384/S3`).
