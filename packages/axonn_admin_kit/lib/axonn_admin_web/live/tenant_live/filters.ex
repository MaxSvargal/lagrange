defmodule AxonnAdminWeb.TenantLive.Filters do
  @moduledoc "The tenant list's filters."

  defmodule Plan do
    @moduledoc "Filters tenants by the plan they are on."
    use AshBackpex.Filters.Select

    @impl Backpex.Filter
    def label, do: "Plan"

    @impl Backpex.Filters.Select
    def prompt, do: "Any plan"

    @impl Backpex.Filters.Select
    def options(_assigns),
      do: Enum.map(Axonn.Tenancy.Plans.keys(), &{Axonn.Tenancy.Plans.label(&1), to_string(&1)})
  end
end
