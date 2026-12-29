# MyApp

A product on the Lagrange framework: the product declaration, the platform
boot, a repo, one resource (`MyApp.Notes.Note`) and one pipeline
(`MyApp.Summarize`) whose one role answers from the model-access fake
in dev and test.

```bash
mix test
```

The tests need PostgreSQL: Docker, an installed PostgreSQL 18, or `DATABASE_URL`.

A real model answers in dev when `ANTHROPIC_API_KEY` is set in the
environment (`config/runtime.exs`).

## Worked example

Lagrange's gate generates this product, installs storage into it with
`mix lagrange_storage.install`, runs its tests, writes its host playbook
with `mix lagrange.host.playbook` and syntax-checks it with
`mix host.converge --dry-run -- --syntax-check`, then runs
`mix lagrange.doctor`, builds its release and boots it (`ops/lib/starter.ex`
in the Lagrange repository). Those are the steps a new product takes, in
order.

## Host

`ops/host.exs` names the release; `ops/ansible/inventory/hosts.yml` holds
one placeholder host in the `platform` group: put your server's address
there before `mix host.converge`. `mix lagrange.host.playbook` rewrites
`ops/ansible/site.yml` from the extensions the product registers; run it
again after installing one.

`mix release` writes `COMMIT` into the release with the commit it was built
from; the host's build refuses a release whose `COMMIT` names another.

## Next steps

Each package's usage rules and DSL cheat sheets say what to declare next:

- `lagrange_kernel`: the product declaration, tenancy, accounts, metering.
- `lagrange_billing`: plans, subscriptions and the payment provider.
- `lagrange_storage`: tenant workspaces, object storage and assets.
- `lagrange_engine`: pipelines, roles, checks, tools and flows.
- `lagrange_resource`: tenant-isolated resources and the scope.
- `lagrange_model_access`: models, credentials and the engine's ports.
