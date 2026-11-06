defmodule Lagrange.Metering.TenantLifecycle do
  @moduledoc """
  Metering's part of a tenant's lifecycle (`platform/FR-013`): retained
  metering records are de-identified when the tenant is finalized, and once
  more after commit (`metering/FR-029`, `metering/FR-031`).
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Tenancy.Lifecycle

  require Logger

  alias Lagrange.Metering.Changes.DeidentifyTenantRecords

  @impl true
  def offboarded(tenant) do
    case DeidentifyTenantRecords.offboard(tenant.id) do
      :ok ->
        :ok

      {:error, reason} ->
        {:refuse, "could not de-identify retained metering records: #{inspect(reason)}"}
    end
  end

  @impl true
  def offboarding_committed(tenant_id) do
    case DeidentifyTenantRecords.deidentify(tenant_id) do
      :ok ->
        :ok

      {:error, reason} ->
        Logger.error(
          "[metering/FR-031] second de-identification sweep failed: #{inspect(reason)}"
        )

        :ok
    end
  end
end
