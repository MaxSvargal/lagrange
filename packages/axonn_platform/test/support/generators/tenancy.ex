defmodule Axonn.Platform.TestSupport.Generators.Tenancy do
  @moduledoc "Tenancy fixtures: tenants and their scopes (`testing/FR-005`)."
  use Ash.Generator

  alias Axonn.Platform.TestSupport.Generators.Accounts

  @doc "A tenant in `provisioning` state."
  def tenant(opts \\ []) do
    changeset_generator(
      Axonn.Tenancy.Tenant,
      :provision,
      defaults: [
        name: sequence(:tenant_name, &"tenant-#{&1}-#{System.unique_integer([:positive])}")
      ],
      overrides: opts,
      actor: Accounts.platform_admin()
    )
  end

  @doc "A provisioned and activated tenant, ready to yield a scope."
  def active_tenant(opts \\ []) do
    tenant = generate(tenant(opts))
    Axonn.Tenancy.activate_tenant!(tenant, actor: Accounts.platform_admin())
  end

  @doc "An active tenant and a platform admin's scope for it."
  def tenant_with_scope(opts \\ []) do
    tenant = active_tenant(opts)
    {:ok, scope} = Axonn.Scope.for_tenant(tenant, actor: Accounts.platform_admin())
    {tenant, scope}
  end

  @doc "A scope with no actor for a fresh active tenant."
  def new_scope do
    {:ok, scope} = Axonn.Scope.for_tenant(active_tenant().id)
    scope
  end
end
