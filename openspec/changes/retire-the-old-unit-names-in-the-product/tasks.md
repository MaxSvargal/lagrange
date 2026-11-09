## 1. Lagrange

- [x] 1.1 Delete the old-name tasks, the `names` scenario's old-unit steps and `legacy_names_test.exs`; drop the five rows. Verify `deployment/FR-288/S1` in `test/old_unit_names_test.exs` and `mix precommit`'s `old_names` step. Oracle: restoring one row fails S1.
  Fault-injection: ops/baselines/old_names.tsv -- restored the `packages/lagrange_host/priv/ansible/roles/toolchain/tasks/as.yml` window row
  Caught-by: packages/lagrange_host/test/old_unit_names_test.exs -- "no old_names row names a host role file for the old units"

## 2. Gates

- [ ] 2.1 `mix precommit` and `mix openspec.check` green.
