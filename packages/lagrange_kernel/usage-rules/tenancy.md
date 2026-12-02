# Tenancy

`Lagrange.Tenancy` owns tenants and is the `Lagrange.Scope.TenantSource`. Every
tenant-scoped call carries a scope built from it.

## Build a scope per unit of work

```elixir
case Lagrange.Scope.for_tenant(tenant_id, actor: user) do
  {:ok, scope} -> MyApp.Projects.list_projects(scope: scope)
  {:error, :tenant_suspended} -> {:error, :suspended}
  {:error, reason} -> {:error, reason}
end
```

- A scope always names an `active` tenant. `:tenant_suspended`,
  `:tenant_provisioning`, `:tenant_offboarding`, `:tenant_not_found` and
  `:tenant_not_determinable` are distinct answers; show each its own way.
- Rebuild the scope on every LiveView mount and reconnect
  (`Lagrange.Scope.from_session/2`). Subscribe to `Lagrange.Tenancy.topic/1` to
  hear about a suspension while connected.

## Tenant jobs use `TenantWorker`

```elixir
defmodule MyApp.Workers.Reindex do
  use Lagrange.Tenancy.Workers.TenantWorker, queue: :tenant_work

  @impl true
  def perform_scoped(%Oban.Job{args: %{"project_id" => project_id}}, scope) do
    MyApp.Search.reindex(project_id, scope: scope)
  end
end

MyApp.Workers.Reindex.new(%{tenant_id: tenant.id, project_id: project.id})
|> Oban.insert()
```

- Put `tenant_id` in the job's args, and ids, never structs or addresses.
- The scope is rebuilt on every attempt. A job for a missing or suspended
  tenant is cancelled, not retried.
- Never write a plain `Oban.Worker` that touches tenant data.
- A job that keeps or reports work a person already has (storing their
  design, a failure mail) takes `mode: :system`: it still runs for a
  suspended tenant and gets `Lagrange.Scope.system_opts/1` instead of a scope.
- A job a suspension cancelled runs again when the tenant resumes, once,
  unless an offboarding came first. A periodic sweep whose next pass covers
  the tenant takes `resume: false`; `:system` jobs default to it.

## Join the lifecycle through configuration

```elixir
defmodule MyApp.Projects.TenantLifecycle do
  @behaviour Lagrange.Tenancy.Lifecycle

  @impl true
  def offboarding(tenant) do
    if MyApp.Projects.deploying?(tenant.id),
      do: {:refuse, "a deploy is still running"},
      else: :ok
  end

  @impl true
  def purge(tenant_id), do: MyApp.Projects.purge(tenant_id)
end
```

```elixir
config :lagrange_kernel, Lagrange.Tenancy.Lifecycle,
  participants: [
    Lagrange.Billing.TenantLifecycle,
    Lagrange.Accounts.TenantLifecycle,
    Lagrange.Metering.TenantLifecycle,
    Lagrange.Storage.TenantLifecycle,
    MyApp.Projects.TenantLifecycle
  ]
```

- Implement only the callbacks you need: `plan/1`, `plan_changed/3`,
  `offboarding/1,2`, `offboarded/1,2`, `offboarding_committed/1`,
  `purge/1`. The two-argument forms receive the action's `:actor`.
- `offboarding` and `offboarded` run inside the action's transaction.
  Return `{:refuse, reason}` to stop it; the reason reaches the caller. Make
  no external call there; enqueue it as an effect.
- Participants run in the listed order. Never name a participant in
  Tenancy's code.

## Change state through the domain

Use `Lagrange.Tenancy.suspend_tenant/3`, `resume_tenant/2`,
`offboard_tenant/2`, `set_tenant_plan/3` and their siblings. Never write a
tenant's `state` or `plan` directly.

## Row-level security sits behind one switch

Every tenant table carries a derived `lagrange_tenant` policy, generated into
the migrations from its attribute multitenancy, or else from its
`tenant_content` key. It admits only rows of the transaction's
`lagrange.tenant`, which the platform repo sets from the action's tenant,
transaction-locally.

```elixir
config :lagrange_kernel, :row_level_security, true

MyApp.Repo.with_tenant(tenant_id, fn -> MyApp.Repo.all(raw_query) end)
```

- A resource on attribute multitenancy declaring `isolated?(false)` gets no
  policy. A `tenant_content` key and a multitenancy attribute that differ
  fail the build.
- The policy is restrictive, with a permissive `lagrange_tenant_base` that
  admits rows only while the table has no other permissive policy: beside a
  product's own policy it only narrows, and alone it admits the current
  tenant's rows.
- A product with its own barrier opts out with
  `config :lagrange_resource, tenant_policy_from_multitenancy: false`, or per
  resource with `row_level_security do derive?(false); reason("...") end`
  (see `lagrange_resource`'s tenant isolation rules). An opted-out table is
  not a tenant table here.
- `Lagrange.Platform.RowLevelSecurity.tables/0` lists the table of every
  resource of the configured domains that carries the policy; the switch and
  `--check` act on those tables.
- Off by default. The release applies the switch after its migrations;
  `mix lagrange.rls --enable | --disable | --check` does it by hand, and
  `--check` names a tenant table without its policy.
- Switching off leaves enforced a table that also carries a policy the
  platform does not own: the release and `mix lagrange.migrate` log
  `row-level security kept on "t"`, and `mix lagrange.rls --disable` names
  the kept tables.
- The platform's own migration replacing the permissive policy is a
  contraction (`@contraction true`); a product's regenerated one is marked
  the same way.
- With it on, an Ash read with a tenant outside a transaction runs in its
  tenant's transaction through the platform repo's `TenantReads`: lists,
  keyset reads, streams, counts, aggregates and `exists?` alike. Give the
  read its scope when it is built (`Ash.Query.for_read/4` with `scope:`); a
  query prepared without a tenant is not routed later.
- `with_tenant/2` remains for a raw query and for a parent without the
  policy that loads an aggregate over a tenant child: without it the child
  rows are not counted. A repo that is not a platform repo still logs a
  warning naming the resource for a read outside a transaction.
- Run the suite with `LagrangeTestKit.RowLevelSecurity.enforced/3` over
  `Lagrange.Platform.RowLevelSecurity.tables/0` before switching it on.
- Never `SET` the tenant for a session: a pooled connection would carry it to
  the next checkout.
- A path that reads across tenants (the purge, the export, a sweep) uses
  `Lagrange.Resource.system_repo/0`, from a named module only. Configure it as
  `config :lagrange_resource, :system_repo`, a repo connecting as the host's
  system role, which bypasses row-level security.

## Declare what leaves with an organization

An organization's export and removal read the resources that declare
`tenant_content` (`tenancy/FR-035`), and nothing else:

- Declaring `tenant_content` commits the resource to both.
- Attribute multitenancy alone gives only the row policy: those rows
  are neither exported nor removed.
- `offboarding :product` with an `offboarding_reason` keeps a resource
  out of both while its row policy stays; a lifecycle participant's
  `purge/1` removes its rows.
- Call `LagrangeTestKit.TenantContent.assert_declared/1` from the
  product's suite: it fails naming each tenant resource that has not
  decided who offboards its rows (`tenancy/FR-036`).

## Offer the export, declare what it skips

An organization's export (`tenancy/FR-031`) writes one JSONL file per
resource the purge removes, its stored objects and a manifest into one
archive, and mails its members a link that works for 24 hours. The archive
is removed after 7 days. Finalizing an offboarding exports first, and the
purge waits for it.

```elixir
case Lagrange.Tenancy.request_export(scope.tenant.id, actor: user) do
  {:ok, export} -> {:ok, export.id}
  {:error, error} -> {:error, Exception.message(error)}
end

{:ok, url} = Lagrange.Tenancy.download_export(token, actor: user, ip: ip)
```

- Put the button where the organization's members manage it; a second
  request while one runs, or within 24 hours, is refused with the export or
  the next allowed time.
- The product serves `GET /exports/:token`, the link the export mails: it
  signs the visitor in and redirects to `Lagrange.Tenancy.download_export/2`'s
  URL, which records who downloaded it.
  Its refusals are `{:error, :not_found}`, `{:error, :expired}`,
  `{:error, :signed_out}` and `{:error, :refused}`, the last for an actor the
  export was not mailed to who is not a member.
  Call the export through `Lagrange.Tenancy` only: `Lagrange.Tenancy.Export`
  is internal and names its configuration, below.
- Attributes marked `sensitive?: true` are never exported. Mark a secret
  sensitive and it stays out.
- A table rebuilt from exported rows declares `export false` with an
  `export_reason`; without the reason it does not compile.
- `config :lagrange_kernel, Lagrange.Tenancy.Export, operators_address: "..."`
  receives the link when an organization has no members left;
  `before_purge: false` turns the pre-purge export off.
- Schedule `Lagrange.Tenancy.crontab/0`: it removes expired archives.
