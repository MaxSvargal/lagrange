## 1. Rename

- [ ] 1.1 Rename to `Lagrange.Outbox` with a delegating `Lagrange.Effects` and a delegating `Lagrange.Effects.Workers.RunEffect` worker. Verify: `platform/FR-021` tests pass unchanged; oracle: their results.
- [ ] 1.2 Expansion migration template for products, with `down`, and its test. Verify: the migration test renames a fixture `available` row, leaves a `completed` row, changes nothing on a second run and restores the row on `down`.
- [ ] 1.3 A job inserted under the old worker name runs. Verify: `platform/FR-021` test with the old worker name; oracle: the run row reaches `done`.
- [ ] 1.4 CHANGELOG Unreleased, deprecation noted. Verify: `mix gatehouse.api` passes. {no-behavior: docs}

## 2. Contraction (next pin)

- [ ] 2.1 Contraction migration template (the same rename, rerun). Verify: its test renames a row inserted under the old name after the expansion.
- [ ] 2.2 Delete `Lagrange.Effects` and the old worker under `### Breaking`, after axonn and Reelsberry ship both migrations. Verify: `git grep "Lagrange.Effects\b" -- packages` names only the CHANGELOG and the pinned prune worker name; `mix gatehouse.api` passes.
