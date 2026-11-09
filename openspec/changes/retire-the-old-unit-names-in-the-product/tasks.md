## 1. Lagrange

- [x] 1.1 Delete the old-name tasks, the `names` scenario's old-unit steps and `legacy_names_test.exs`; drop the five rows. Verify `deployment/FR-288/S1` in `test/old_unit_names_test.exs` and `mix precommit`'s `old_names` step. Oracle: restoring one row fails S1.
  Fault-injection: restored the `toolchain/tasks/as.yml` row in `ops/baselines/old_names.tsv`.
  Caught-by: `test/old_unit_names_test.exs`.

## 2. Gates

- [ ] 2.1 `mix precommit` and `mix openspec.check` green.
