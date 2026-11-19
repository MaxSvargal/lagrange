defmodule Lagrange.Hosting.TestSupport.Migrations.AddPressureEviction do
  @moduledoc """
  The gateway's production-eviction switch and a build's wait for room, for
  the package's suite (`sandbox/FR-324`, `sandbox/FR-329`).
  """

  use Ecto.Migration

  def change do
    alter table(:hosting_beam_gateways) do
      add(:evict_production, :boolean)
    end

    alter table(:hosting_deployments) do
      add(:waiting_since, :utc_datetime_usec)
      add(:wait_detail, :text)
    end
  end
end
