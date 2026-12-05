# lagrange_kernel usage rules

The services every Lagrange product runs on: tenancy, accounts, billing,
metering, operators, storage, assets, mail, effects and webhooks. A product
declares itself with `Lagrange.Product` and reaches the platform through its
domains' code interfaces.

Lagrange is not on hexdocs: `mix usage_rules.docs <Module>` reads a module's
docs at the pin, and each package's DSL options are in
`deps/lagrange/packages/*/documentation/dsls/`.

## Everything tenant-scoped takes a scope

```elixir
{:ok, scope} = Lagrange.Scope.for_tenant(tenant_id, actor: user)
Lagrange.Assets.list_assets_for_project(project_id, scope: scope)
```

- Build the scope with `Lagrange.Scope`, fresh for each request, LiveView
  mount, reconnect and job attempt. Never cache one in a process or a
  global.
- A missing `scope:` raises `Ash.Error.Invalid`. That raise is the
  enforcement; never pass `authorize?: false` or a bare `tenant:` to get
  past it.
- Call the domain's code interface (`Lagrange.Accounts.invite/3`,
  `Lagrange.Tenancy.suspend_tenant/3`). Never build a changeset for a
  platform resource by hand.

## The host owns the processes and the repo

- Name the repo under `config :lagrange_kernel, :repo` and read it through
  `Lagrange.Platform.Config`; never name a product's repo in platform code.
- Read the platform's variables in `runtime.exs` through
  `Lagrange.Product.Runtime.config/2`, never `System.get_env` for a platform key.
- Supervise `{Lagrange.Platform, product: MyApp.Product}`, the one child that runs
  the boot checks and starts the repo, PubSub, the job queue and every extension.
- Leave out each key equal to a package's default, and state a fact about the
  product on its definition, not in config (`platform/FR-079`, `platform/FR-102`).
- A suite starts the same tree with `LagrangeTestKit.start_platform/1`.
- A package reads its environment in its `Config` module only.
- Set `LAGRANGE_SECRET_KEY` (`openssl rand -base64 32`) on every host and keep
  it with the backups: it opens every declared secret (`lagrange_resource:secrets`).
  A production boot without a valid one stops.

## The platform names no product

Platform code never names a product module. Products join through
configuration and behaviours: `config :lagrange_kernel, product:`, lifecycle
participants, a payment provider, inbound sources, webhook catalogues.

Declare the languages a product's people may read it in with a `locales`
block in `Lagrange.Product`; read them with `Lagrange.Product.Info.locales/1`.

## No external call inside a transaction

HTTP, mail, the payment provider, object storage and subprocesses run in a
declared effect (`lagrange_resource:effects`), never in a change, validation
or `after_action`. The `effects.check` gate reports one.

## The framework checkout

Only `mix.exs` names the checkout, through `lagrange/1`. Code that needs the
checkout's files at run time or in a test calls
`Lagrange.Product.framework_root/0`; never evaluate a `lagrange.exs` file.

## The host playbook

A generated `ops/**/site.yml` is derived by `mix lagrange.host.playbook`.
List `{:"host playbook", Mix.Tasks.Lagrange.Host.Playbook}` in the
`.gatehouse.exs` precommit gates; its `Mix.Tasks.Lagrange.Host.Playbook.findings/1` reports a committed
playbook that drifted from the extensions.

## The kernel kit's functions

The kit ships in the package's `test_kit/` directory, compiled only in `:test`. Each public
function, by module (`testing/FR-1567`):

- `Lagrange.Platform.Test`: `Test.settle/0,1` runs the jobs on the platform's queues, and those
  they enqueue, until a pass runs nothing, and raises past `deadline_ms:`; `Test.queues/0`
  lists those queues; `Test.surface/0` is this kit's rows of the test kit's surface
  (`testing/FR-055`). (check: kit_usage_rules)
- `Lagrange.TestKit.Context`, the `given:` tag: `Context.build/1,2` is the context
  `tags[:given]` names, `Context.names/0` every name `given:` accepts, `Context.scope_for/1,2` a
  scope for a tenant and an actor, and `Context.tenant_opts/1,2` the Ash options that scope a
  call to a tenant. (check: kit_usage_rules)
- `Generators.Accounts`: `Accounts.confirmed_user/0,1`, `Accounts.membership/2`,
  `Accounts.normal_actor/0,1` (no platform privileges, for a refusal test) and
  `Accounts.platform_admin/0,1`. (check: kit_usage_rules)
- `Generators.Tenancy`: `Tenancy.tenant/0,1` (in `provisioning`), `Tenancy.active_tenant/0,1`,
  `Tenancy.new_scope/0` (no actor, a fresh active tenant) and `Tenancy.tenant_with_scope/0,1`
  (a platform admin's scope). (check: kit_usage_rules)

## Sub-rules

- `lagrange_kernel:product`: declaring the product.
- `lagrange_kernel:tenancy`: scopes, tenant jobs and the lifecycle.
- `lagrange_kernel:accounts`: users, members, notifications and operators.
- `lagrange_kernel:billing_and_metering`: providers, plans and the ledger.
- `lagrange_kernel:effects_and_webhooks`: where a reaction runs, the outbox
  and webhooks.
- `lagrange_kernel:extensions`: an extension's declaration and its installer.
- `lagrange_kernel:storage_and_http`: assets, object keys, run directories
  and outbound HTTP.
- `lagrange_kernel:integrations`: declaring outside providers and
  delivering through an organization's connection.

<!-- dsl:start: written by `mix gatehouse.dsl_rules --write`; edit the extension's docs -->

## DSL reference

### `Lagrange.Passkeys.Strategy`

`authentication.strategies.passkey`: Sign in with a passkey through WebAuthn conditional mediation.

```elixir
passkey do
  passkey_resource MyApp.Accounts.Passkey
  challenge_resource MyApp.Accounts.PasskeyChallenge
end
```

### `Lagrange.Product.Dsl`

`names`: Departures from the names the app name derives.

```elixir
names do
  test_database "shop_test"
end
```

`identity`: Who the product is to the people it serves.

```elixir
identity do
  name "Shop Floor"
  currency :usd
end
```

`sign_in`: How a person signs in to the product.

```elixir
sign_in do
  methods [:passkey]
  registration :invitation
end
```

`engine`: What the engine runs for the product.

```elixir
engine do
  pipelines MyApp.Pipelines
end
```

`tenancy`: How the product's tenants live.

```elixir
tenancy do
  participants [MyApp.Tenancy.Archive]
end
```

`billing`: How the product charges.

```elixir
billing do
  payments LagrangePayments.Providers.Stripe
end
```

`notifications`: The notification subjects, besides the platform's own, and the channels.

```elixir
notifications do
  subject :report_failed, sender: MyApp.Senders.ReportFailed
  channel :in_app, adapter: Lagrange.Accounts.Notification.InApp
end
```

`notifications.subject`: A notification subject a person can turn on or off.

```elixir
subject :report_failed, sender: MyApp.Senders.ReportFailed, default: [:email]
```

`notifications.channel`: A channel notifications leave through.

```elixir
channel :in_app, adapter: Lagrange.Accounts.Notification.InApp
```

`guidance`: The guidance kinds, in the order a person is asked.

```elixir
guidance do
  kind :house_style
end
```

`guidance.kind`: A guidance kind.

```elixir
kind :house_style
```

`meters`: The meters, in the order they are reported.

```elixir
meters do
  meter :input_tokens, unit: :token
  meter :requests, unit: :request
end
```

`meters.meter`: A quantity the product meters.

```elixir
meter :requests, unit: :request
```

`inbound`: The inbound webhook sources.

```elixir
inbound do
  source :telegram, verifier: MyApp.Inbound.Telegram
end
```

`inbound.source`: An inbound webhook source.

```elixir
source :telegram, verifier: MyApp.Inbound.Telegram
```

`integrations`: The outside providers organizations connect to, and the product's own directions.

```elixir
integrations do
  provider :acme_sms, direction: :sms, adapter: MyApp.Integrations.AcmeSms
end
```

`integrations.direction`: A kind of outside message besides the platform's `:sms` and `:mail`.

```elixir
direction :pager, adapter: MyApp.Integrations.Pager
```

`integrations.provider`: An outside provider an organization may connect to.

```elixir
provider :acme_sms, direction: :sms, adapter: MyApp.Integrations.AcmeSms
```

`capabilities`: The capabilities whose processes, queues and routes the release holds.

```elixir
capabilities do
  capability :app_hosting
end
```

`capabilities.capability`: A capability the product owns, as `:app_hosting`.

```elixir
capability :app_hosting
```

`extensions`: The extensions the release runs, in start order.

```elixir
extensions do
  extension MyApp.Extension
end
```

`extensions.extension`: A `Lagrange.Extension` the release runs.

```elixir
extension MyApp.Extension
```

`departures`: The places the product departs from the standard shape on purpose; `Lagrange.Product.Wiring.findings/1` does not report them.

```elixir
departures do
  departure :repo, "Pool sized by the host"
end
```

`departures.departure`: A departure from the standard shape, and why it stays.

```elixir
departure :repo, "Pool sized by the host"
```

`locales`: The languages besides English, in the order the picker lists them.

```elixir
locales do
  locale :zh, name: "中文", english: "Chinese"
end
```

`locales.locale`: A language the product is read in, besides English.

```elixir
locale :zh, name: "中文", english: "Chinese"
```

<!-- dsl:end -->
