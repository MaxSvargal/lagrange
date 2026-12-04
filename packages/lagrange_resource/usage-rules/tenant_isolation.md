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

`Lagrange.Resource.Verifiers.TenantIsolation` holds the resource to it:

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
- `Lagrange.Resource.Info.tenant_isolation_isolated?/1` answers `true`,
  `false`, `:by_check` or `nil`. Compare with `== true`; never negate it.

## Adopting it by name

A resource whose rows belong to one tenant names
`Lagrange.Resource.TenantOwned` beside `Lagrange.Resource`:

```elixir
use Ash.Resource,
  domain: MyApp.Catalog,
  data_layer: AshPostgres.DataLayer,
  authorizers: [Ash.Policy.Authorizer],
  extensions: [Lagrange.Resource, Lagrange.Resource.TenantOwned]
```

It adds the `tenant_id` attribute (`allow_nil?(false)`), `multitenancy`
on that attribute, the `[:tenant_id, :id]` index, the recognised policy
for `:read`, `:update` and `:destroy`, `isolated?(true)` and
`tenant_content key(:tenant_id)`.

- What the resource writes itself wins: a `tenant_id` attribute, a
  `multitenancy` block, that index, a policy whose condition names the
  action type, an `isolated?` declaration or a `tenant_content` key.
- The policies authorize the tenant's own updates and destroys. Write a
  policy for the type to refuse them.
- The policies come after any `OperatorAccess` bypass, and the verifier
  grades the list the resource ends up with.
- A resource that needs `global?(true)`, `isolated?(false)` or
  `:by_check` writes its own block for it.

## Creates

A filter expression compares only the caller's input on a create: no row
exists yet. When a create points at a parent row, authorize with
`{Lagrange.Scope.Checks.OwnsParent, parent: Parent, attribute: :parent_id}`
so the parent's persisted owner is compared with the scope. See
`lagrange_resource:scope`.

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
  every create (`Lagrange.Resource.Changes.TenantFromParent`); input never
  sets it.
- `removed_with: relationship` deletes these rows with that parent.
  `kept: "reason"` instead keeps them. Never both.
- A nullable key needs `unowned_rows: "reason"`.
- Declaring `tenant_content` commits the resource to the platform's
  export and removal of a leaving organization (`tenancy/FR-035`).
  Attribute multitenancy alone gives only the row policy below: the
  platform neither exports nor removes those rows.
- Content the product offboards itself declares `offboarding :product`
  with an `offboarding_reason`. The platform's export and removal skip it,
  the row policy stays, and a lifecycle participant's `purge/1` removes
  the rows.
- A product holds its resources to this from its own suite:

  ```elixir
  test "every tenant resource declares its offboarding" do
    LagrangeTestKit.TenantContent.assert_declared(Application.fetch_env!(:my_app, :ash_domains))
  end
  ```

  It names each resource with an organization column and no
  `tenant_content`, and each `offboarding :product` resource when no
  participant implements `purge/1` (`tenancy/FR-036`).

## Row-level security

An AshPostgres resource gets the derived `lagrange_tenant_policy` statement,
which `mix ash.codegen` writes into its migration:

- On `multitenancy` with `strategy :attribute`, the policy reads that
  attribute, with or without `tenant_content`. `isolated?(false)` opts out:
  the resource gets no policy.
- Otherwise a `tenant_content` key gives the policy on that key.
- A `tenant_content` key and a multitenancy attribute that differ fail the
  build (`Lagrange.Resource.Verifiers.TenantKey`): name one attribute in both.
- The policy reads the transaction-local setting
  `Lagrange.Resource.RowLevelSecurity.setting/0` names; the platform repo
  sets it from the action's tenant.
- The policy is `AS RESTRICTIVE`: beside a product's own policy on the same
  table it only narrows what that policy admits. A permissive
  `lagrange_tenant_base` statement comes with it and admits rows only while
  the table carries no other permissive policy, so alone the pair admits
  exactly the current tenant's rows.
- A product that keeps its own barrier on every table sets
  `config :lagrange_resource, tenant_policy_from_multitenancy: false`: attribute
  multitenancy then derives nothing, and a `tenant_content` key still does.
- One resource opts out with a reason, which may not be blank:

  ```elixir
  row_level_security do
    derive?(false)
    reason("the product keeps its own tenant_isolation policy on tenant_id")
  end
  ```

  Either opt-out drops the statements and the change and preparation that
  set the tenant. The rows still belong to one tenant: this is not
  `isolated?(false)`.
- A product that keeps the derived policy gets, from its next
  `mix ash.codegen`, a migration replacing the old permissive policy with the
  two new statements. Mark it `@contraction true`, registered with
  `Module.register_attribute(__MODULE__, :contraction, persist: true)`: the
  migration check refuses it otherwise, as it changes who may read existing
  rows.

## Testing

The kit ships in the package's `test_kit/` directory and is compiled only
when the package is built in `:test`.

- `use Lagrange.Resource.Test.Isolation, domain: MyApp.Catalog` generates
  one test per resource with the recognised policy and per primary `read`,
  `update` and `destroy`, each run against two tenants (`platform/FR-005`
  to `platform/FR-007`). `except:` replaces the platform's exceptions. (check: kit_usage_rules)
- A resource whose `tenant_isolation` section declares `isolated?(false)`
  or `isolated?(:by_check)` is excepted with that section's reason
  (`testing/FR-1467`); the glue module under `config :lagrange_resource,
  :test_isolation` adds the platform's own exceptions through its
  `exceptions/0` callback and gives a fresh tenant's scope through `scope/0`. (check: kit_usage_rules)
- Its functions: `Isolation.cases/1` (every case of a domain),
  `Isolation.generated_cases/1,2` (the cases no exception names),
  `Isolation.platform_exceptions/0` (the glue's exceptions),
  `Isolation.two_tenants/0` (two fresh tenants' scopes), `Isolation.check/3`
  (`:isolated` when the second tenant's row was not returned, changed or
  removed) and `Isolation.uncovered/2` (the tenant-scoped resources with no
  case and no exception). (check: kit_usage_rules)
