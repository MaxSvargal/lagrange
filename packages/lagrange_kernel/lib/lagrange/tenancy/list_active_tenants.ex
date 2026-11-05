defmodule Lagrange.Tenancy.ListActiveTenants do
  @moduledoc """
  `AshOban.ListTenants` backed by `Lagrange.Tenancy.list_active_tenants/1`, the
  source every tenant fan-out uses, so they agree on who is active.
  """
  @moduledoc tier: :public

  @behaviour AshOban.ListTenants

  alias Lagrange.Tenancy

  @impl AshOban.ListTenants
  def list_tenants(_opts) do
    {:ok, tenants} = Tenancy.list_active_tenants(authorize?: false)
    Enum.map(tenants, & &1.id)
  end
end
