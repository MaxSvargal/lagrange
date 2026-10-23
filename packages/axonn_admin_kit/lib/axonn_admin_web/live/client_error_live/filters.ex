defmodule AxonnAdminWeb.ClientErrorLive.Filters do
  @moduledoc "The browser error list's filters."

  defmodule Tenant do
    @moduledoc "Filters errors by tenant."
    use AshBackpex.Filters.Select

    @impl Backpex.Filter
    def label, do: "Tenant"

    @impl Backpex.Filters.Select
    def prompt, do: "Any tenant"

    @impl Backpex.Filters.Select
    def options(assigns), do: AxonnAdminWeb.AuditLive.Filters.tenant_options(assigns)
  end
end
