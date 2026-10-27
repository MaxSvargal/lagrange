# axonn_platform usage rules

The services every Axonn product runs on: tenancy, accounts, billing,
metering, operators, storage, assets, mail, effects and webhooks. A product
declares itself with `Axonn.Product` and reaches the platform through its
domains' code interfaces.

## Everything tenant-scoped takes a scope

```elixir
{:ok, scope} = Axonn.Scope.for_tenant(tenant_id, actor: user)
Axonn.Assets.list_assets_for_project(project_id, scope: scope)
```

- Build the scope with `Axonn.Scope`, fresh for each request, LiveView
  mount, reconnect and job attempt. Never cache one in a process or a
  global.
- A missing `scope:` raises `Ash.Error.Invalid`. That raise is the
  enforcement; never pass `authorize?: false` or a bare `tenant:` to get
  past it.
- Call the domain's code interface (`Axonn.Accounts.invite/3`,
  `Axonn.Tenancy.suspend_tenant/3`). Never build a changeset for a
  platform resource by hand.

## The host owns the processes and the repo

- Name the host's PubSub, task supervisor and Oban under
  `config :axonn_platform, Axonn.Platform`, and the repo under
  `config :axonn_resource, :repo`. Read them through
  `Axonn.Platform.Config`; never name `Axonn.Repo` in platform code.
- Start `Axonn.Platform.Supervisor` after the repo, PubSub and Oban.
- A package reads its environment in its `Config` module only.

## The platform names no product

Platform code never names a product module. Products join through
configuration and behaviours: `config :axonn_platform, product:`, lifecycle
participants, a payment provider, inbound sources, webhook catalogues.

## No external call inside a transaction

HTTP, mail, the payment provider, object storage and subprocesses run in a
declared effect (`axonn_resource:effects`), never in a change, validation
or `after_action`. The `effects.check` gate reports one.

## Sub-rules

- `axonn_platform:product`: declaring the product.
- `axonn_platform:tenancy`: scopes, tenant jobs and the lifecycle.
- `axonn_platform:accounts`: users, members, notifications and operators.
- `axonn_platform:billing_and_metering`: providers, plans and the ledger.
- `axonn_platform:effects_and_webhooks`: the outbox and webhooks.
- `axonn_platform:storage_and_http`: assets, object keys, run directories
  and outbound HTTP.
