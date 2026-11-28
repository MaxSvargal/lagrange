defmodule Lagrange.Resource.TenantOwned do
  @moduledoc """
  The tenant plumbing of a resource whose rows belong to one tenant, adopted
  by naming it (`platform/FR-054`):

      use Ash.Resource,
        domain: MyApp.Catalog,
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [Lagrange.Resource, Lagrange.Resource.TenantOwned]

  The resource then carries, as if it had written them: a `tenant_id` uuid
  attribute (`allow_nil?(false)`, `public?(true)`), `multitenancy` with
  `strategy(:attribute)` on it, a postgres index on `[:tenant_id, :id]`, a
  policy per `:read`, `:update` and `:destroy` of

      authorize_if(expr(tenant_id == ^context(:tenant_id)))

  `tenant_isolation` with `isolated?(true)`, and `tenant_content` keyed on
  `:tenant_id`.

  Each element the resource writes itself wins. The policies are appended,
  after any bypass `Lagrange.Resource.OperatorAccess` prepends, and
  `Lagrange.Resource.Verifiers.TenantIsolation` grades the final list. A
  resource that refuses `:update` or `:destroy` to a tenant writes its own
  policy for the type.

  It needs `Lagrange.Resource` and `Ash.Policy.Authorizer` beside it; with a
  data layer other than `AshPostgres.DataLayer` no index is added.
  """
  @moduledoc tier: :extension

  use Spark.Dsl.Extension,
    transformers: [Lagrange.Resource.TenantOwned.Transformers.AddTenancy]
end
