defmodule Lagrange.Hosting.TenantLifecycle do
  @moduledoc """
  Hosting's part of a tenant's lifecycle (`platform/FR-013`): a plan change
  re-derives the availability of every environment the account owns, in the
  plan change's transaction (`tenancy/FR-010`).

  `availability_mode` is stored, not calculated, because the idle sweep
  (`Lagrange.Hosting.Workers.IdleSandboxSweepWorker`) filters on it in the
  database. It stops nothing: a downgraded production environment becomes
  `:on_demand` and the idle sweep stops it when idle. One failed
  re-derivation aborts the plan change. `authorize?: false` because the actor
  already passed the plan action's policy, and a scoped read would miss
  environments the actor is not a member of.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Tenancy.Lifecycle

  require Ash.Query

  alias Lagrange.Hosting.Environment

  @impl true
  def plan_changed(tenant, _from, _to) do
    with {:ok, environments} <- owned_environments(tenant) do
      Enum.reduce_while(environments, :ok, &rederive/2)
    end
  end

  defp rederive(environment, :ok) do
    case Ash.update(environment, %{}, action: :rederive_availability, authorize?: false) do
      {:ok, _updated} -> {:cont, :ok}
      {:error, reason} -> {:halt, {:error, reason}}
    end
  end

  # `owner_ref` is the tenant id as an opaque string; `ash_sandbox` holds no
  # foreign key into host tables.
  defp owned_environments(tenant) do
    Environment
    |> Ash.Query.filter(owner_ref == ^to_string(tenant.id))
    |> Ash.read(authorize?: false)
  end
end
