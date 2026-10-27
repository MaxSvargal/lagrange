defmodule LagrangeAdminWeb.ClientErrorLive.Filters do
  @moduledoc "The browser error list's filters."
  @moduledoc tier: :internal

  defmodule Tenant do
    @moduledoc "Filters errors by tenant."
    @moduledoc tier: :internal
    use AshBackpex.Filters.Select

    @impl Backpex.Filter
    def label, do: "Tenant"

    @impl Backpex.Filters.Select
    def prompt, do: "Any tenant"

    @impl Backpex.Filters.Select
    def options(assigns), do: LagrangeAdminWeb.AuditLive.Filters.tenant_options(assigns)
  end
end
