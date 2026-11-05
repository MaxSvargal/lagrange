## ADDED Requirements

### Requirement: `deployment/FR-235` - any product checks its migrations against the serving release

`lagrange_kernel` SHALL ship `mix lagrange.migrations.check`, which
applies the rules of `deployment/FR-072` and `deployment/FR-090` to each
migration added since `--base` (default: the merge base with `main`), or
to the paths it is given. It SHALL find migrations under
`priv/repo/migrations` of each app of the Mix project unless `--paths`
names others. The migration classifier SHALL live in `lagrange_kernel`,
and the task's code SHALL name no product.

#### Scenario: a product's unmarked drop {#deployment/FR-235/S1}
- **GIVEN** a fixture project `shop` whose new migration under `priv/repo/migrations` removes a column and is not marked `@contraction true`
- **WHEN** the task runs
- **THEN** it fails naming the migration and the operation

#### Scenario: a marked contraction with its move passes {#deployment/FR-235/S2}
- **WHEN** the same migration declares `@contraction true` and `@moves [Shop.Moves.CopyNotes]`
- **THEN** the task passes

#### Scenario: an old migration is not read {#deployment/FR-235/S3}
- **GIVEN** a migration that drops a column and exists at the base
- **WHEN** the task runs with no paths
- **THEN** it passes
