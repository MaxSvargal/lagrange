# LagrangeGen

Generators for an Ash and Phoenix application whose entities live in
`<App>.Content` and whose pages share `<App>Web.PageData` and
`<App>Web.Operations`. Each generator writes the code and its test once.
After that, both belong to the application. A second run with the same
arguments changes nothing.

| Task | Writes |
| --- | --- |
| `mix lagrange_gen.gen.backend` | the repo, the `<App>.Content` domain, their configuration and the test sandbox |
| `mix lagrange_gen.gen.entity Note body:string title:string:required` | the resource with visitor scoping, its domain entries, a migration, a test; in an app with `lagrange_resource` and an `examples_product:` also its `verification` section, a companion per action and its domain's laws |
| `mix lagrange_gen.gen.field Task priority:integer` | the attribute, a migration, a test |
| `mix lagrange_gen.gen.relation Task note --belongs-to Note` | the relationship, a migration, a test |
| `mix lagrange_gen.gen.page /notes` | the page, its route, a test |
| `mix lagrange_gen.gen.operation rename_task --entity Task --kind update --inputs title` | the operation, its form on a page, a test that submits it filled, blank and at another visitor's row |
| `mix lagrange_gen.gen.acceptance adding_a_task` | a test under `test/acceptance/` written against what a visitor sees |
| `mix lagrange_gen.install` | the agent setup: `usage_rules` with the Lagrange, Ash and Phoenix skills and the `openspec-*` skills, `AGENTS.md`, `CLAUDE.md`, a `setup` alias that links the OpenSpec schemas and the git hooks, the `precommit`, `prepush` and `openspec.check` aliases those hooks run, the `gatehouse` and `gatehouse_openspec` dependencies and a default `.gatehouse.exs` |

Every task accepts `--yes` to apply without asking.

```elixir
{:lagrange_gen, "~> 0.1", only: [:dev, :test], runtime: false}
```
