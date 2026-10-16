# Tenant isolation

## Declare exactly one

```elixir
tenant_isolation do
  isolated?(true)
end

tenant_isolation do
  isolated?(false)
  reason("the skill catalog is platform data: one row set serves every tenant")
end

tenant_isolation do
  isolated?(:by_check)
  reason("the row is the tenant: reads compare id with ^context(:tenant_id)")
end
```

`Axonn.Resource.Verifiers.TenantIsolation` holds the resource to it:

| Declaration | Build |
|---|---|
| `isolated?(true)` with the recognised policy | compiles |
| `isolated?(true)` with nothing about the tenant | **fails** |
| `isolated?(true)` with a tenant comparison spelled another way | compiles, logged by name |
| `isolated?(false)` or `:by_check` with a non-blank `reason` | compiles |
| `isolated?(false)` or `:by_check` without a `reason` | **fails** |
| nothing, on a resource with `tenant_id` or `owner_ref` | **fails** |
| nothing, on a resource with no tenant identifier | compiles |

## The recognised policy

```elixir
authorize_if expr(tenant_id == ^context(:tenant_id))
```

Either side may hold the ref, through a relationship (`run.tenant_id`) or
as `tenant_ref`. A check module that exports `isolates_on/0` is recognised
too, on a resource carrying the attribute it names.

- Write the spelling above. Another spelling compiles but is named in the
  log for a person to grade.
- The policy's condition is not graded: isolating `:read` only still
  counts. Isolate every action that touches rows.
- A `reason` says why, in words a reviewer can check. Never write a
  placeholder.
- `Axonn.Resource.Info.tenant_isolation_isolated?/1` answers `true`,
  `false`, `:by_check` or `nil`. Compare with `== true`; never negate it.

## Creates

A filter expression compares only the caller's input on a create: no row
exists yet. When a create points at a parent row, authorize with
`{Axonn.Scope.Checks.OwnsParent, parent: Parent, attribute: :parent_id}`
so the parent's persisted owner is compared with the scope. See
`axonn_resource:scope`.

## Tenant content

A resource whose rows are an organization's content says so, for the
offboarding removal:

```elixir
tenant_content do
  key :tenant_id
  from :run
  removed_with :run
end
```

- `key` is an attribute of this resource.
- `from: relationship` copies the key from that `belongs_to` parent on
  every create (`Axonn.Resource.Changes.TenantFromParent`); input never
  sets it.
- `removed_with: relationship` deletes these rows with that parent.
  `kept: "reason"` instead keeps them. Never both.
- A nullable key needs `unowned_rows: "reason"`.

## Testing

In the platform's test env, `use Axonn.Resource.Test.Isolation, domain:
MyApp.Catalog` generates one test per resource with the recognised policy
and per primary `read`, `update` and `destroy`, each run against two
tenants. Exceptions come from the glue module in
`config :axonn_resource, :test_isolation`. The kit is compiled from
`test/support` only when the package is built in `:test`; it is not part
of the published package.
