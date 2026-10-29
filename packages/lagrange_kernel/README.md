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
config :lagrange_platform, product: MyApp.Product

config :lagrange_platform, Lagrange.Platform,
  pubsub: MyApp.PubSub,
  task_supervisor: MyApp.TaskSupervisor

config :lagrange_resource,
  repo: MyApp.Repo,
  tenant_source: Lagrange.Tenancy,
  effects_outbox: Lagrange.Outbox

config :lagrange_platform, Lagrange.Tenancy.Tenant,
  member_resource: Lagrange.Accounts.Membership,
  period_platform_tokens: Lagrange.Billing.Calculations.PeriodPlatformTokens

config :lagrange_storage, Lagrange.Assets.Asset, project_resource: MyApp.Projects.Project

config :lagrange_platform, Lagrange.Tenancy.Lifecycle,
  participants: [
    Lagrange.Billing.TenantLifecycle,
    Lagrange.Accounts.TenantLifecycle,
    Lagrange.Metering.TenantLifecycle,
    Lagrange.Storage.TenantLifecycle
  ]
```

`Lagrange.Platform.Application.boot!/0` refuses to boot a release whose
`product:` is unset or names a module that does not use `Lagrange.Product`,
and lists every failing boot check in one message (`platform/FR-068`). The
checks include `identity_base_url`, `identity_from` and the
`Lagrange.Metering.Changes.DeidentifyTenantRecords, key:` (at least 32 bytes).
The framework reads none of them from the OS environment: map your own
variables to these keys in `config/runtime.exs` (`platform/FR-070`).
`Lagrange.Platform.Application.children/3` starts
`Lagrange.Storage.Repository.Guard` first, so a node without git refuses to
boot too.

Every name a person reads (page titles, passkey prompts, the TOTP issuer, mail
and the MCP server) is the product's declared identity name; set
`product_name:` under `config :lagrange_platform, Lagrange.Platform` to show a
different one (`platform/FR-069`).

`Lagrange.Tenancy.Tenant` and `Lagrange.Assets.Asset` read their keys at compile
time. The object store, the storage root, the mailer and the token signing
secret are runtime settings; see `usage-rules/storage_and_http.md` and
`usage-rules/accounts.md`.

Start the platform after the repo, PubSub and Oban:

```elixir
children = [
  MyApp.Repo,
  {Phoenix.PubSub, name: MyApp.PubSub},
  {Task.Supervisor, name: MyApp.TaskSupervisor},
  {Oban, Application.fetch_env!(:my_app, Oban)},
  Lagrange.Platform.Supervisor
] ++ Lagrange.Storage.Extension.children([])
```

`Lagrange.Storage.Extension.children/1` (in `lagrange_storage`) starts the
workspace session registry; `Lagrange.Platform.Application.children/3` adds it
for you when storage is registered.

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
