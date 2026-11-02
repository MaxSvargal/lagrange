# lagrange_kernel

The services every Lagrange product runs on: accounts, tenancy, metering,
operators, passkeys, mail, effects and webhooks. A product declares what it is
with `Lagrange.Product`; the platform serves it by that declaration. Billing is
`lagrange_billing` and storage and assets are `lagrange_storage`, each an
extension on the kernel; `lagrange_platform` depends on all three for
products that still name it.

It sits below the engine and the products. It depends on `lagrange_resource`,
and on no umbrella app and not on `lagrange_engine`.

## What it provides

- `Lagrange.Product`: the product declaration (identity, notification
  subjects, guidance kinds, meters, inbound webhook sources, capabilities),
  read through `Lagrange.Product.Declaration`.
- `Lagrange.Tenancy`: tenants and their lifecycle. It is the
  `Lagrange.Scope.TenantSource` every scope is built from.
  `Lagrange.Tenancy.Lifecycle` is the extension point other contexts join, and
  `Lagrange.Tenancy.Workers.TenantWorker` is the base for tenant-scoped jobs.
- `Lagrange.Accounts`: users, memberships, invitations, email domain claims,
  API tokens and notification preferences. `Lagrange.Passkeys` is the passkey
  sign-in strategy.
- `Lagrange.Operators`: platform staff, who sign in to the admin app and are
  never `Lagrange.Accounts.User`s.
- `Lagrange.Metering`: the ledger of what was consumed, on whose behalf, and
  the spend bounds.
- `Lagrange.Outbox`: the transactional outbox behind `Lagrange.Resource.Effects`.
- `Lagrange.Webhooks`: signed outbound webhooks and verified inbound ones.
- `Lagrange.Verification`: DNS ownership checks.
- `Lagrange.Mailer`, `Lagrange.Http`: the one way out for mail and for HTTP calls.
- `Lagrange.Platform.Supervisor` and `Lagrange.Platform.Config`: the package's
  processes and the host's names for them.

## Adding it to a product

```elixir
# mix.exs
{:lagrange_kernel, path: "../../packages/lagrange_kernel", env: Mix.env()},
{:lagrange_billing, path: "../../packages/lagrange_billing", env: Mix.env()},
{:lagrange_storage, path: "../../packages/lagrange_storage", env: Mix.env()}
```

```elixir
# config/config.exs
config :lagrange_kernel, product: MyApp.Product, repo: MyApp.Repo

# config/runtime.exs
for {app, opts} <- Lagrange.Product.Runtime.config(MyApp.Product, config_env()) do
  config app, opts
end

# lib/my_app/application.ex
children = [{Lagrange.Platform, product: MyApp.Product}, MyAppWeb.Endpoint]
```

A key equal to a package's default stays out of the product's config. A fact about
the product sits on its definition: its name under `identity`, `payments` under
`billing`, `participants` under `tenancy`, `pipelines` and `event_sinks` under `engine`
(`platform/FR-102`). `Lagrange.Product.Runtime.config/2` reads the environment under
the names the name table holds (`platform/FR-087`).

`Lagrange.Platform` runs the boot checks and starts the repo, PubSub, the job queue
and every extension's children, in one order (`platform/FR-086`). `oban:` overrides
what `config :my_app, Oban` holds. A product's own children go ahead of it to outlive
the job queue, or after it to use what it started.

The boot checks refuse a release whose `product:` is unset or names a module that
does not use `Lagrange.Product`, and list every failing check in one message
(`platform/FR-068`). `Lagrange.Storage.Repository.Guard` starts first, so a node
without git refuses to boot too.

Every name a person reads (page titles, passkey prompts, the TOTP issuer, mail
and the MCP server) is the product's declared identity name (`platform/FR-069`).

`Lagrange.Tenancy.Tenant` and `Lagrange.Assets.Asset` read their keys at compile
time. The object store, the storage root, the mailer and the token signing
secret are runtime settings; see `usage-rules/storage_and_http.md` and
`usage-rules/accounts.md`.

A suite starts the same tree with `LagrangeTestKit.start_platform(product: MyApp.Product)`
in `test/test_helper.exs`, under the `test` alias `test: "test --no-start"`, because the
application starts on a database the kit has made (`testing/FR-920`).

The platform's workers run on the Oban queues `:effects`, `:tenant_work`,
`:tenant_purge`, `:tenancy_reconcile`, `:metering_write`, `:notifications`,
`:identity_mail`, `:content_backfill` and `:maintenance`, and
`Lagrange.Billing.Extension` adds `:billing_events`; give each a limit in
the host's Oban config. `:maintenance` runs the platform's sweeps (passkey challenge
expiry, idempotency-key pruning, the asset sweep) one at a time.

## Usage

A product declares itself once:

```elixir
defmodule MyApp.Product do
  use Lagrange.Product

  identity do
    name("My App")
    currency(:usd)
  end

  billing do
    payments(LagrangePayments.Providers.Stripe)
  end

  notifications do
    subject(:report_ready, sender: MyApp.Senders.ReportReady)
  end

  meters do
    meter(:input_tokens, unit: :token)
    meter(:requests, unit: :request)
  end

  inbound do
    source(:telegram, verifier: MyApp.Inbound.Telegram)
  end
end
```

Tenant-scoped work runs with a scope, in a request and in a job alike:

```elixir
defmodule MyApp.Workers.Summarize do
  use Lagrange.Tenancy.Workers.TenantWorker, queue: :default

  @impl true
  def perform_scoped(%Oban.Job{args: %{"project_id" => project_id}}, scope) do
    MyApp.Projects.summarize(project_id, scope: scope)
  end
end

%{tenant_id: Lagrange.Scope.tenant_id(scope), project_id: project.id}
|> MyApp.Workers.Summarize.new()
|> Oban.insert()
```

The usage rules (`usage-rules.md` and `usage-rules/`) state how to declare
a product, join the tenant lifecycle, run side effects and reach outside
services.

## License

MIT. See `LICENSE`.
