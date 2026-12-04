## MODIFIED Requirements

### Requirement: `verification/FR-990` — a product's generated skills that lag their usage rules fail its gate

Gatehouse SHALL offer a `:usage_rules` step a project names in `gates:`. It SHALL run `mix
usage_rules.sync --check` from the project root in the `dev` environment, whatever environment
the gate and its shell run in, and fail when the sync would change a file. Its fix SHALL be
`MIX_ENV=dev mix usage_rules.sync --yes`, which `mix fix` runs whatever environment the gate
runs in. In `precommit` it SHALL run when the diff touches `mix.exs`, `mix.lock` at the root or
a file under `.claude/skills/`. It SHALL NOT be a Gatehouse default, since it needs the
`usage_rules` dependency. `mix lagrange_gen.install`'s default `.gatehouse.exs` SHALL name it in
both gates.

#### Scenario: skills in step with their rules pass {#verification/FR-990/S1}
- **WHEN** the sync would change nothing
- **THEN** the step passes

#### Scenario: a changed page fails and names the fix {#verification/FR-990/S2}
- **WHEN** a managed page differs from what the sync would write
- **THEN** the step fails with the sync's output and its fix is `MIX_ENV=dev mix usage_rules.sync --yes`

#### Scenario: a diff that cannot change a skill skips the step {#verification/FR-990/S3}
- **WHEN** the diff touches only a file under `lib/`
- **THEN** the step reports itself unaffected and does not run

#### Scenario: the check runs in dev under any shell {#verification/FR-990/S4}
- **WHEN** the shell exports `MIX_ENV=test` and a `MIX_BUILD_PATH`
- **THEN** the check runs in `dev`, under `_build/dev`

#### Scenario: an installed product's default gates name the step {#verification/FR-990/S5}
- **WHEN** `mix lagrange_gen.install` writes `.gatehouse.exs`
- **THEN** its `precommit` and `prepush` gates both name `:usage_rules`

