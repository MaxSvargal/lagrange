if Mix.env() == :test do
  defmodule Lagrange.Platform.TestSupport.ExamplesProduct do
    @moduledoc """
    The platform's tenants and actors for the derived examples, the default
    when a product names no module of its own (`verification/FR-1233/S2`): a
    registered user with no platform privileges holding a membership of a fresh
    active tenant, so a policy that reads memberships admits it (the unsaved
    tenant of the compile-time probe gets a plain actor and a plain scope, as
    it has no row to read back), and the database sandbox: the flow engine's
    when one is loaded, else the platform data case's. A platform package's
    domain suite thus needs no product file of its own. `:operator` is built
    for a written example; the matrix leaves it out, since an operator needs a
    house tenant.
    """
    @moduledoc tier: :internal

    @behaviour Lagrange.Examples.Product

    alias Lagrange.Platform.TestSupport.Generators.{Accounts, Tenancy}

    @data_case Lagrange.Platform.DataCase

    @impl true
    def tenant(_opts), do: Tenancy.active_tenant()

    @impl true
    def actor(:member, %{__meta__: %{state: :built}}), do: Accounts.normal_actor()

    def actor(:member, tenant) do
      {user, _password} = Accounts.user()
      Accounts.membership(user, tenant)
      user
    end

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
    def scope(%{__meta__: %{state: :built}} = tenant, actor),
      do: %Lagrange.Scope{tenant: tenant, actor: actor}

    def scope(tenant, actor) do
      {:ok, scope} = Lagrange.Scope.for_tenant(tenant, actor: actor)
      scope
    end

    @impl true
    def probe_tenant, do: struct(Lagrange.Tenancy.Tenant, id: Ash.UUID.generate(), state: :active)

    @impl true
    def sandbox(tags) do
      cond do
        flows = Lagrange.Examples.Flows.impl() -> flows.sandbox(tags)
        Code.ensure_loaded?(@data_case) -> @data_case.setup_sandbox(tags)
        true -> :ok
      end
    end

    defp operator do
      operator =
        {Lagrange.Operators.Operator, %{disabled_at: nil}}
        |> Ash.Generator.seed_generator()
        |> Ash.Generator.generate()

      Ash.get!(Lagrange.Operators.Operator, operator.id, authorize?: false)
    end
  end
end
