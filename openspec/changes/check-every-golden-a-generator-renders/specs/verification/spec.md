## ADDED Requirements

### Requirement: `verification/FR-9108` - a template formats the same named alone or with the project

A file under a package's `priv/templates` SHALL format to the same text
when `mix format` names it alone, with or without `--no-compile` (the
commit hook and the diff-narrowed format step), as when `mix format` runs
on the whole project. The templates' `.formatter.exs` SHALL list in
`locals_without_parens` each DSL local its templates write without parens,
and a guard test SHALL fail naming each template whose two formats differ.

#### Scenario: every template formats one way {#verification/FR-9108/S1}
- **GIVEN** the repository's `packages/*/priv/templates`
- **WHEN** the guard test formats each template named alone with `--no-compile` and compares it with the whole-project result
- **THEN** no template differs, `packages/lagrange_gen/priv/templates/subscriptions/domain.ex` among them

#### Scenario: a template that formats two ways is named {#verification/FR-9108/S2}
- **GIVEN** a fixture templates directory whose `.formatter.exs` keeps `resource` without parens only through `import_deps`, and a template writing `resource Billing.Plan`
- **WHEN** the guard test runs on it
- **THEN** it fails naming that template and the local `resource`
