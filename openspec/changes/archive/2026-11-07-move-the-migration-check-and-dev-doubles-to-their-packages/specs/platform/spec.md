## ADDED Requirements

### Requirement: `platform/FR-217` - a base template comment speaks to the application's editor

`mix lagrange_gen.check_comments` SHALL fail on each comment under
`lagrange_gen`'s `priv/base`, or under `--root`, that matches
`materializ` or `scaffold` without regard to case, matches a `--forbid`
pattern, or repeats a line of at least 30 characters from the `--guide`
file, printing `path:line: comment`. It SHALL read `#` lines in Elixir,
YAML, TOML and shell files, `<%# %>` and `<%!-- --%>` anywhere, and `//`
lines in JavaScript and TypeScript. Lagrange's precommit SHALL run it.

#### Scenario: a comment about the generator {#platform/FR-217/S1}
- **WHEN** a file under `priv/base` holds `# materialized by the generator`
- **THEN** the task fails printing that file, line and comment

#### Scenario: a product's own pattern and guide {#platform/FR-217/S2}
- **GIVEN** a root whose `.ex` file holds `# See Shop.Builder` and a comment repeating a 40-character line of `guide.md`
- **WHEN** the task runs with `--forbid 'Shop\.'` and `--guide guide.md`
- **THEN** it fails printing both comments

#### Scenario: a rule for the application passes {#platform/FR-217/S3}
- **WHEN** every comment under the root states a rule for the generated application
- **THEN** the task passes
