# The tenant scope

`Lagrange.Scope` is the only carrier of tenant identity. There is no ambient
scope: no global, process dictionary or default.

## Build one per entry point

| Entry point | Call |
|---|---|
| a tenant or its id | `Lagrange.Scope.for_tenant(tenant_or_id, actor: user)` |
| a web request | `Lagrange.Scope.from_conn(conn)` |
| a LiveView `mount` and every reconnect | `Lagrange.Scope.from_session(session, actor: user)` |
| an Oban job, on every attempt | `Lagrange.Scope.from_job_args(args)` |

- Each answers `{:ok, scope}` only for an `:active` tenant, re-read through
  the configured `Lagrange.Scope.TenantSource`. Never cache a scope across
  requests, reconnects or job retries.
- Handle each error: `:tenant_not_determinable`, `:tenant_not_found`,
  `:tenant_provisioning`, `:tenant_suspended`, `:tenant_offboarding`.
  Never fall back to a default tenant.
- `from_conn/2` reads `conn.assigns.tenant_id`, then the session's
  `"tenant_id"`, and takes `conn.assigns.current_user` as the actor.
- Put `"tenant_id"` in a job's args when enqueuing; `from_job_args/2`
  reads it.

## Use it

```elixir
MyApp.Catalog.list_orders!(scope: scope)
Ash.read!(MyApp.Catalog.Order, scope: scope)
```

- The scope supplies the actor, the tenant and `context.tenant_id`. A
  tenant-scoped call without it raises.
- `Lagrange.Scope.tenant_id/1` reads the id; never reach into the struct.

## Create-time ownership

On a create there is no row yet, so a filter policy only compares the
caller's own input. When the create points at a parent row, check the
parent's persisted owner:

```elixir
policy action_type(:create) do
  authorize_if {Lagrange.Scope.Checks.OwnsParent, parent: MyApp.Catalog.Order, attribute: :order_id}
end
```

- `owner:` names the parent's tenant field (default `:tenant_id`).
- `two_sided?: false` only for a row that carries no `tenant_id` itself.
- Building another check, use `Lagrange.Scope.Checks.scope_tenant/1`,
  `owner_of/3` and `agrees?/3`.

## API grants

`authorize_if {Lagrange.Scope.Checks.Granted, grant: "runs:write"}` narrows
an API token to its grants. A scope with no `:api_grants` in its context,
a person or a worker, passes.
