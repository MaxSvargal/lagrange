## 1. Rename

- [ ] 1.1 Rename to `Lagrange.Outbox` with a delegating `Lagrange.Effects`. Verify: `platform/FR-021` tests pass unchanged; oracle: their results.
- [ ] 1.2 Expansion migration template for products, and its test. Verify: the migration test renames a fixture `oban_jobs` row.
- [ ] 1.3 CHANGELOG Unreleased, deprecation noted. Verify: `mix gatehouse.api` passes. {no-behavior: docs}
