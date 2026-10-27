# axonn_platform

The services every Axonn product runs on: accounts, tenancy, billing,
metering, operators, passkeys, storage, assets, mail, effects and webhooks.
A product declares what it is with `Axonn.Product`; the platform serves it
by that declaration.

It sits below the engine and the products. It depends on `axonn_resource`
and `axonn_payments`, and on no umbrella app and not on `axonn_engine`.

## What it provides

- `Axonn.Product`: the product declaration (identity, notification
  subjects, guidance kinds, meters, inbound webhook sources, capabilities),
  read through `Axonn.Product.Declaration`.
- `Axonn.Tenancy`: tenants and their lifecycle. It is the
  `Axonn.Scope.TenantSource` every scope is built from.
  `Axonn.Tenancy.Lifecycle` is the extension point other contexts join, and
  `Axonn.Tenancy.Workers.TenantWorker` is the base for tenant-scoped jobs.
- `Axonn.Accounts`: users, memberships, invitations, email domain claims,
  API tokens and notification preferences. `Axonn.Passkeys` is the passkey
  sign-in strategy.
- `Axonn.Operators`: platform staff, who sign in to the admin app and are
  never `Axonn.Accounts.User`s.
- `Axonn.Billing`: plans, subscriptions and the payment provider boundary,
  `AxonnPayments.Provider`.
- `Axonn.Metering`: the ledger of what was consumed, on whose behalf, and
  the spend bounds.
- `Axonn.Assets` and `Axonn.Storage`: a project's files in the object
  store, and a run's directory on this host.
- `Axonn.Effects`: the outbox behind `Axonn.Resource.Effects`.
- `Axonn.Webhooks`: signed outbound webhooks and verified inbound ones.
- `Axonn.Verification`: DNS ownership checks.
- `Axonn.Mailer`, `Axonn.Http`: the one way out for mail and for HTTP calls.
- `Axonn.Platform.Supervisor` and `Axonn.Platform.Config`: the package's
  processes and the host's names for them.

## Adding it to a product

```elixir
# mix.exs
{:axonn_platform, path: "../../packages/axonn_platform", env: Mix.env()}
```

```elixir
# config/config.exs
config :axonn_platform, product: MyApp.Product

config :axonn_platform, Axonn.Platform,
  pubsub: MyApp.PubSub,
  task_supervisor: MyApp.TaskSupervisor

config :axonn_resource,
  repo: MyApp.Repo,
  tenant_source: Axonn.Tenancy,
  effects_outbox: Axonn.Effects.Outbox

config :axonn_platform, Axonn.Tenancy.Tenant,
  member_resource: Axonn.Accounts.Membership,
  period_platform_tokens: Axonn.Billing.Calculations.PeriodPlatformTokens

config :axonn_platform, Axonn.Assets.Asset, project_resource: MyApp.Projects.Project

config :axonn_platform, Axonn.Tenancy.Lifecycle,
  participants: [
    Axonn.Billing.TenantLifecycle,
    Axonn.Accounts.TenantLifecycle,
    Axonn.Metering.TenantLifecycle,
    Axonn.Storage.TenantLifecycle
  ]
```

`Axonn.Tenancy.Tenant` and `Axonn.Assets.Asset` read their keys at compile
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
  Axonn.Platform.Supervisor
]
```

The platform's workers run on the Oban queues `:effects`, `:tenant_work`,
`:tenant_purge`, `:tenancy_reconcile`, `:billing_events`,
`:metering_write`, `:notifications`, `:identity_mail`,
`:content_backfill` and `:hosting_reconcile`; give each a limit in the
host's Oban config.

## Usage

A product declares itself once:

```elixir
defmodule MyApp.Product do
  use Axonn.Product

  identity do
    name("My App")
    currency(:usd)
    payments(AxonnPayments.Providers.Stripe)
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
  use Axonn.Tenancy.Workers.TenantWorker, queue: :default

  @impl true
  def perform_scoped(%Oban.Job{args: %{"project_id" => project_id}}, scope) do
    MyApp.Projects.summarize(project_id, scope: scope)
  end
end

%{tenant_id: Axonn.Scope.tenant_id(scope), project_id: project.id}
|> MyApp.Workers.Summarize.new()
|> Oban.insert()
```

The usage rules (`usage-rules.md` and `usage-rules/`) state how to declare
a product, join the tenant lifecycle, run side effects and reach outside
services.

## License

MIT. See `LICENSE`.
