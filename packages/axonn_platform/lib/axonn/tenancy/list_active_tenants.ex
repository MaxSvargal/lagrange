defmodule Axonn.Tenancy.ListActiveTenants do
  @moduledoc """
  `AshOban.ListTenants` backed by `Axonn.Tenancy.list_active_tenants/1`, the
  same source `Axonn.Tenancy.Workers.AllTenantsWorker` uses, so trigger and worker
  fan-outs agree on who is active.
  """

  @behaviour AshOban.ListTenants

  alias Axonn.Tenancy

  @impl AshOban.ListTenants
  def list_tenants(_opts) do
    {:ok, tenants} = Tenancy.list_active_tenants(authorize?: false)
    Enum.map(tenants, & &1.id)
  end
end
