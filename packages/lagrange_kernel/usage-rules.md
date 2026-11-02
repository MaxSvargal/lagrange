# lagrange_platform usage rules

The services every Lagrange product runs on: tenancy, accounts, billing,
metering, operators, storage, assets, mail, effects and webhooks. A product
declares itself with `Lagrange.Product` and reaches the platform through its
domains' code interfaces.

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

## The platform names no product

Platform code never names a product module. Products join through
configuration and behaviours: `config :lagrange_kernel, product:`, lifecycle
participants, a payment provider, inbound sources, webhook catalogues.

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

## Sub-rules

- `lagrange_platform:product`: declaring the product.
- `lagrange_platform:tenancy`: scopes, tenant jobs and the lifecycle.
- `lagrange_platform:accounts`: users, members, notifications and operators.
- `lagrange_platform:billing_and_metering`: providers, plans and the ledger.
- `lagrange_platform:effects_and_webhooks`: the outbox and webhooks.
- `lagrange_platform:storage_and_http`: assets, object keys, run directories
  and outbound HTTP.
