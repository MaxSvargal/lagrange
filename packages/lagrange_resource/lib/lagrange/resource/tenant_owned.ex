defmodule Lagrange.Resource.TenantOwned do
  @moduledoc """
  The tenant plumbing of a resource whose rows belong to one tenant, adopted
  by naming it (`platform/FR-054`):

      use Ash.Resource,
        domain: MyApp.Catalog,
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [Lagrange.Resource, Lagrange.Resource.TenantOwned]

  The resource then carries, as if it had written them:

      attributes do
        attribute :tenant_id, :uuid do
          allow_nil?(false)
          public?(true)
        end
      end

      multitenancy do
        strategy(:attribute)
        attribute(:tenant_id)
      end

      postgres do
        custom_indexes do
          index([:tenant_id, :id])
        end
      end

      policies do
        policy action_type(:read) do
          authorize_if(expr(tenant_id == ^context(:tenant_id)))
        end

        # the same for :update and for :destroy
      end

      tenant_isolation do
        isolated?(true)
      end

      tenant_content do
        key(:tenant_id)
      end

  Each element the resource writes itself wins: its own `tenant_id`
  attribute, a `multitenancy` strategy, an index on `[:tenant_id, :id]`, a
  policy whose condition names that action type, an `isolated?` declaration
  or a `tenant_content` key. The policies are appended, after any bypass
  `Lagrange.Resource.OperatorAccess` prepends, and
  `Lagrange.Resource.Verifiers.TenantIsolation` grades the list the resource
  ends up with.

  A policy for `:update` or `:destroy` authorizes the tenant's own rows. A
  resource that refuses those to a tenant writes its own policy for the type.

  It needs `Lagrange.Resource` and `Ash.Policy.Authorizer` beside it, and the
  index needs `AshPostgres.DataLayer`; with another data layer no index is
  added.
  """
  @moduledoc tier: :extension

  use Spark.Dsl.Extension,
    transformers: [Lagrange.Resource.TenantOwned.Transformers.AddTenancy]
end
