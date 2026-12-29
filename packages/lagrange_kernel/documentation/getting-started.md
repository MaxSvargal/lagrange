# Getting started

A new product on Lagrange starts from the starter: a product declaration, the
platform boot, a repo, one resource and one pipeline with one role, with
tests that run the pipeline against the model-access fake.

```bash
mix igniter.new my_product --install lagrange_kernel
cd my_product
mix test
```

The tests need PostgreSQL: Docker or an installed PostgreSQL 18, so the test
kit can start one, or `DATABASE_URL`. Nothing calls a model provider. With `ANTHROPIC_API_KEY` in
the environment, `config/runtime.exs` binds the real model outside tests.

## The generated files

| File | What it is |
| --- | --- |
| `mix.exs` | the project, with the Lagrange packages and the test kit |
| `.formatter.exs` | the formatter, with the Ash and Ecto rules |
| `.gatehouse.exs` | the gates `mix precommit` and `mix check` run, and the contexts |
| `connection.ceiling` | the framework keys `config/*.exs` may set, which `mix check` holds |
| `README.md` | how to run it and where to go next |
| `config/config.exs` | the product, its repo and its domains |
| `config/dev.exs` | the dev database and the engine bound to the fakes |
| `config/prod.exs` | the mailer's HTTP client, `Swoosh.ApiClient.Req` |
| `config/test.exs` | the test database and the fakes |
| `config/runtime.exs` | the real model, when `ANTHROPIC_API_KEY` is set |
| `lib/my_product/product.ex` | the product declaration (`use Lagrange.Product`) |
| `lib/my_product/application.ex` | the platform, the one child of its supervision tree |
| `lib/my_product/repo.ex` | the repo |
| `lib/my_product/notes.ex` | the domain holding `Note` |
| `lib/my_product/notes/note.ex` | a tenant-owned resource |
| `lib/my_product/pipelines.ex` | the registry of the product's pipelines |
| `lib/my_product/summarize.ex` | the `summarize` pipeline: one stage, one role |
| `lib/my_product/summarize/summarizer.ex` | the role, its prompt and its artifact |
| `priv/repo/migrations/20261025120000_create_notes.exs` | the `notes` table |
| `test/test_helper.exs` | the test database, migrated over every package's migrations |
| `test/support/data_case.ex` | the case for tests that touch the database |
| `test/my_product/notes_test.exs` | a note is seen only in its own tenant |
| `test/my_product/summarize_test.exs` | a run of `summarize` completes with the fake's answer |
| `ops/host.exs` | the host data: the release `mix host.*` deploys |
| `ops/ansible/inventory/hosts.yml` | one placeholder `platform` host; put your server's address there |
| `ops/ansible/tools.pin` | the Ansible release the host tasks run under |
| `ops/ansible/requirements.yml` | the Ansible collections the host roles use |

`my_product` is the application's name; the installer takes it from the
project. In an existing project it edits `mix.exs` and the config instead
of replacing them, and writes the other files only when absent.

Add a package later with `mix igniter.install <package>`, e.g.
`mix igniter.install lagrange_storage`: it registers the extension and
writes its config keys.

`mix lagrange.host.playbook` writes the host playbook, `ops/ansible/site.yml`,
from the extensions the product registers; run it again after each install.
`mix host.converge --dry-run -- --syntax-check` checks it without a host.

## Next steps

Each package's usage rules and DSL cheat sheets say what to declare next:

- `lagrange_kernel`: the product declaration, tenancy, accounts, billing.
- `lagrange_engine`: pipelines, roles, checks, tools and flows.
- `lagrange_resource`: tenant-isolated resources and the scope.
- `lagrange_model_access`: models, credentials and the engine's ports.
