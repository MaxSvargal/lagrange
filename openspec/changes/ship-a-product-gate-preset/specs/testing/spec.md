## ADDED Requirements

### Requirement: `testing/FR-1132` — a product names the framework's gate preset

A project's gate configuration MAY name the product preset. Its `precommit`, `prepush` and OpenSpec checks SHALL then run the preset's steps, plus the steps the project lists, minus the steps it skips. Each skip MUST carry a reason, and the gate brief SHALL list every skip with its reason.

#### Scenario: the preset brings the skipped steps {#testing/FR-1132/S1}
- **GIVEN** a product whose `.gatehouse.exs` says `gates: [preset: :product]` and lists no steps
- **WHEN** the developer runs `mix gatehouse.brief --gates`
- **THEN** precommit lists `text`, `readonly`, `registries`, `test_integrity`, `deprecations` and `shellcheck`, and prepush adds `sobelow` and `test.affected`

#### Scenario: a skip without a reason {#testing/FR-1132/S2}
- **GIVEN** `gates: [preset: :product, skip: [:text]]`
- **WHEN** any gate runs
- **THEN** it stops naming `text` and asking for a reason

### Requirement: `testing/FR-1133` — shell scripts are checked by a built-in step

The gate SHALL check shell scripts with shellcheck at warning severity, on the changed scripts in precommit and on every tracked script when run whole, naming each finding's file and line. A machine without shellcheck SHALL fail the step with how to install it.

#### Scenario: a warning in a changed script {#testing/FR-1133/S1}
- **GIVEN** a changed `.sh` file with an unquoted variable expansion
- **WHEN** precommit runs with the preset
- **THEN** the `shellcheck` step fails naming the file and line, and an unchanged script is not read

### Requirement: `testing/FR-1134` — the preset plans steps from the diff

The preset's default planner SHALL run `format`, `shellcheck`, `test_put_env`, `ash_codegen` and `doc_links` only on what a change can affect, and whole when a change touches their configuration or check.

#### Scenario: a change with no shell script {#testing/FR-1134/S1}
- **GIVEN** a change touching only `lib/my_app/notes.ex`
- **WHEN** precommit runs with the preset
- **THEN** `shellcheck` is skipped and `format` runs on that file alone

### Requirement: `testing/FR-1135` — lanes come from the tier registry

The framework SHALL provide a lane table that derives a project's test lanes from its apps and the tier registry, leaving their sizing to the machine budget. The tier registry SHALL be a public interface, and the project's tier file SHALL be read from the gate configuration.

#### Scenario: a product tier becomes a lane {#testing/FR-1135/S1}
- **GIVEN** a product whose tier file declares a `:browser` tier that runs in its own lane
- **WHEN** `mix gatehouse.lanes` prints the lane table
- **THEN** it lists a `browser` lane, and no lane carries a pinned `at_once`

### Requirement: `testing/FR-1136` — upstreamed rules are configured, not copied

The rules a product needs about framework usage and general project hygiene SHALL ship in the framework and read their roots and allow-lists from the project's gate configuration. No shipped rule SHALL name a product.

#### Scenario: a framework rule on a product tree {#testing/FR-1136/S1}
- **GIVEN** a product with the preset, its app root configured, and a file that reads platform state the way the platform-reads rule forbids
- **WHEN** `source_rules` runs
- **THEN** it fails naming the rule, the file and the line

#### Scenario: a product name creeps into a shipped rule {#testing/FR-1136/S2}
- **GIVEN** a shipped rule module whose source names a product
- **WHEN** its package's suite runs
- **THEN** a test fails naming the module and the line

### Requirement: `testing/FR-1137` — install enables the gate plugin's hooks

`mix gatehouse.install` SHALL enable the OpenSpec gate plugin in the project's Claude settings when that package is a dependency, keeping existing settings, so that its hooks run in a session.

#### Scenario: install on a project with no settings {#testing/FR-1137/S1}
- **GIVEN** a project with `gatehouse_openspec` and no `.claude/settings.json`
- **WHEN** the developer runs `mix gatehouse.install`
- **THEN** the settings enable the plugin and `mix gatehouse.hooks.check` lists its hooks
