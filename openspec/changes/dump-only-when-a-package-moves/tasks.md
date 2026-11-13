## 1. The dump gate

- [ ] 1.1 Test first: in `packages/lagrange_host/test/pg_live_cluster_test.exs` add tests for `deployment/FR-384/S1` and `S2` that play `package_dump.yml` with the installed versions equal, newer, older and absent against the pin. Oracle: on the current task the newer case writes a dump and reports `changed` (red); the equal case writes none and the older and absent cases write one each (green). Verify: the new newer-build test fails before 1.2 and passes after.
- [ ] 1.2 Replace the inequality in the `when` of the dump task in `packages/lagrange_host/priv/ansible/roles/databases/tasks/package_dump.yml` with a per-package `dpkg --compare-versions` read (`changed_when: false`, `check_mode: false`) and "any package moves", by design D1. Verify: `mix test packages/lagrange_host/test/pg_live_cluster_test.exs` passes; `mix precommit` is green.
  Fault-injection: the `when` reverts to the list inequality; the newer-build test sees a dump file and a `changed` dump step.
  Caught-by: `packages/lagrange_host/test/pg_live_cluster_test.exs` (`deployment/FR-384/S1`).
