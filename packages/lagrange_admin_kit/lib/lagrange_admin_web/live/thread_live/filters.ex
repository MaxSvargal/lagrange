defmodule LagrangeAdminWeb.ThreadLive.Filters do
  @moduledoc "The thread list's filters."
  @moduledoc tier: :internal

  defmodule Tenant do
    @moduledoc "Filters threads by their tenant."
    @moduledoc tier: :internal
    use AshBackpex.Filters.Select

    @impl Backpex.Filter
    def label, do: "Tenant"

    @impl Backpex.Filters.Select
    def prompt, do: "Any tenant"

    @impl Backpex.Filters.Select
    def options(assigns), do: LagrangeAdminWeb.AuditLive.Filters.tenant_options(assigns)
  end

  defmodule Started do
    @moduledoc "Filters threads by the day they started."
    @moduledoc tier: :internal
    use AshBackpex.Filters.Range

    @impl Backpex.Filter
    def label, do: "Started"

    @impl Backpex.Filters.Range
    def type, do: :date
  end

  defmodule Outcome do
    @moduledoc "Filters threads by how their latest run ended, or that it is still going."
    @moduledoc tier: :internal
    use AshBackpex.Filters.Select

    @impl Backpex.Filter
    def label, do: "Latest run"

    @impl Backpex.Filters.Select
    def prompt, do: "Any outcome"

    @impl Backpex.Filters.Select
    def options(_assigns) do
      for state <- [:completed, :failed, :cancelled, :expired, :running],
          do: {Atom.to_string(state), Atom.to_string(state)}
    end
  end
end
