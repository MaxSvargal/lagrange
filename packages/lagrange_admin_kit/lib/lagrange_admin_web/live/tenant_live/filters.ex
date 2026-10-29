defmodule LagrangeAdminWeb.TenantLive.Filters do
  @moduledoc "The tenant list's filters."
  @moduledoc tier: :internal

  defmodule Plan do
    @moduledoc "Filters tenants by the plan they are on."
    @moduledoc tier: :internal
    use AshBackpex.Filters.Select

    @impl Backpex.Filter
    def label, do: "Plan"

    @impl Backpex.Filters.Select
    def prompt, do: "Any plan"

    @impl Backpex.Filters.Select
    def options(_assigns),
      do:
        Enum.map(
          Lagrange.Tenancy.Plans.keys(),
          &{Lagrange.Tenancy.Plans.label(&1), to_string(&1)}
        )
  end
end
