# Changelog

## Unreleased

- `mix lagrange.install` gives a product on Lagrange its agent setup: a
  `usage_rules` configuration that builds the `lagrange-framework` skill
  (and `ash-framework` and `phoenix-framework` for a direct dependency)
  and syncs the `openspec-*` skills, `AGENTS.md` and `CLAUDE.md`, a
  `setup` alias that links the OpenSpec schemas and the git hooks, the
  `precommit`, `prepush` and `openspec.check` aliases those hooks run in
  the `test` environment, the `gatehouse` and `gatehouse_openspec`
  dependencies, a default `.gatehouse.exs` and `/openspec/schemas` in
  `.gitignore`. A second run changes nothing a product configured.

### Breaking

- Removed, as nothing in Lagrange or its products calls them:
  `LagrangeGen.Base.root/0`, `LagrangeGen.Build.form_path/2` and
  `LagrangeGen.router/1`.
