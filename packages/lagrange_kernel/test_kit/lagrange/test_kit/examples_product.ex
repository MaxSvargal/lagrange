if Mix.env() == :test do
  defmodule Lagrange.Platform.TestSupport.ExamplesProduct do
    @moduledoc """
    The platform's tenants and actors for the derived examples, the default
    when a product names no module of its own (`verification/FR-1233/S2`): a
    member with no platform privileges of a fresh active tenant. `:operator`
    is built for a written example; the matrix leaves it out, since an
    operator needs a house tenant.
    """
    @moduledoc tier: :internal

    @behaviour Lagrange.Examples.Product

    alias Lagrange.Platform.TestSupport.Generators.{Accounts, Tenancy}

    @impl true
    def tenant(_opts), do: Tenancy.active_tenant()

    @impl true
    def actor(:member, _tenant), do: Accounts.normal_actor()
    def actor(:platform_admin, _tenant), do: Accounts.platform_admin()
    def actor(:operator, _tenant), do: operator()

    @impl true
    def tenant_state(tenant, :active), do: tenant

    @impl true
    def actor_kinds, do: [:member, :platform_admin]

    @impl true
    def tenant_states, do: [:active]

    @impl true
    def member, do: :member

    @impl true
    def scope(tenant, actor) do
      {:ok, scope} = Lagrange.Scope.for_tenant(tenant, actor: actor)
      scope
    end

    @impl true
    def probe_tenant, do: struct(Lagrange.Tenancy.Tenant, id: Ash.UUID.generate(), state: :active)

    defp operator do
      operator =
        {Lagrange.Operators.Operator, %{disabled_at: nil}}
        |> Ash.Generator.seed_generator()
        |> Ash.Generator.generate()

      Ash.get!(Lagrange.Operators.Operator, operator.id, authorize?: false)
    end
  end
end
