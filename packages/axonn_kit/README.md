# AxonnKit

Generators for an Ash and Phoenix application whose entities live in
`<App>.Content` and whose pages share `<App>Web.PageData` and
`<App>Web.Operations`. Each generator writes the code and its test once.
After that, both belong to the application. A second run with the same
arguments changes nothing.

| Task | Writes |
| --- | --- |
| `mix axonn_kit.gen.backend` | the repo, the `<App>.Content` domain, their configuration and the test sandbox |
| `mix axonn_kit.gen.entity Note body:string title:string:required` | the resource with visitor scoping, its domain entries, a migration, a test |
| `mix axonn_kit.gen.field Task priority:integer` | the attribute, a migration, a test |
| `mix axonn_kit.gen.relation Task note --belongs-to Note` | the relationship, a migration, a test |
| `mix axonn_kit.gen.page /notes` | the page, its route, a test |
| `mix axonn_kit.gen.operation rename_task --entity Task --kind update --inputs title` | the operation, its form on a page, a test that submits it filled, blank and at another visitor's row |
| `mix axonn_kit.gen.acceptance adding_a_task` | a test under `test/acceptance/` written against what a visitor sees |

Every task accepts `--yes` to apply without asking.

```elixir
{:axonn_kit, "~> 0.1", only: [:dev, :test], runtime: false}
```
