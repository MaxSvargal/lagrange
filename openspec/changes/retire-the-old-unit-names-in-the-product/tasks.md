## 1. Lagrange

- [ ] 1.1 Delete the old-name tasks, the `names` scenario's old-unit steps and `legacy_names_test.exs`; drop the five rows. Verify `deployment/FR-288/S1` in `test/old_unit_names_test.exs` and `mix precommit`'s `old_names` step. Oracle: restoring one row fails S1.

## 2. Axonn

- [ ] 2.1 Add `retire_old_names` (removes the old links and units, writes `/var/lib/axonn/old-names-retired`, skips when it exists), declared in `ops/ansible/roles/roles.exs`. Verify with a converge of staging: the first run writes the marker, the second changes nothing.

## 3. Gates

- [ ] 3.1 `mix precommit` and `mix openspec.check` green in both repositories.
