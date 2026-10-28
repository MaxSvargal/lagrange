## 1. Rename

- [x] 1.1 Rename to `Lagrange.Outbox` with a delegating `Lagrange.Effects` and a delegating `Lagrange.Effects.Workers.RunEffect` worker. Verify: `platform/FR-021` tests pass unchanged; oracle: their results.
  - Decided 2026-10-29: `Lagrange.Effects` stays an empty Ash domain (`validate_config_inclusion?: false`) that delegates the outbox's code interface, so a product whose `ash_domains` still lists it boots; `Lagrange.Effects.Outbox` stays as a delegating `Lagrange.Resource.Effects.Outbox`, so a product's `effects_outbox: Lagrange.Effects.Outbox` keeps recording effects. Each delegate carries `@deprecated "... Removed after 2026-12-31."`.
  - Decided 2026-10-29: the retention key moves to `config :lagrange_platform, Lagrange.Outbox, retention_days:` without a fallback; neither product sets it. Named under `### Breaking`.
  - Decided 2026-10-29: `ops/contexts.exs` gets an `Outbox` context at rank 0 and keeps `Effects` at rank 1, so the shims may name the outbox.
  - Product side: done in the product's pin-bump adoption.
- [x] 1.2 Expansion migration template for products, with `down`, and its test. Verify: the migration test renames a fixture `available` row, leaves a `completed` row, changes nothing on a second run and restores the row on `down`.
  - Decided 2026-10-29: the templates are plain migrations under `packages/lagrange_platform/priv/templates/migrations/`, module `MyApp.Repo.Migrations.*`, which a product copies and renames; `test/lagrange/outbox/worker_name_migrations_test.exs` drives them through `Ecto.Migrator`.
  - Product side: done in the product's pin-bump adoption.
- [x] 1.3 A job inserted under the old worker name runs. Verify: `platform/FR-021` test with the old worker name; oracle: the run row reaches `done`.
- [x] 1.4 CHANGELOG Unreleased, deprecation noted. Verify: `mix gatehouse.api` passes. {no-behavior: docs}
  - Decided 2026-10-29: `packages/lagrange_platform/CHANGELOG.md` is new; `### Deprecated` names the shims and the two templates.

## 2. Contraction (next pin)

- [x] 2.1 Contraction migration template (the same rename, rerun). Verify: its test renames a row inserted under the old name after the expansion.
  - Product side: done in the product's pin-bump adoption.
- [x] 2.2 Delete `Lagrange.Effects` and the old worker under `### Breaking`, after axonn and Reelsberry ship both migrations. Verify: `git grep "Lagrange.Effects\b" -- packages` names only the CHANGELOG and the pinned prune worker name; `mix gatehouse.api` passes.
  - Decided 2026-10-29: moved to the change `remove-the-effects-shims`, because it waits on both products shipping both migrations, which this change cannot do; this change archives with the shims in place.
