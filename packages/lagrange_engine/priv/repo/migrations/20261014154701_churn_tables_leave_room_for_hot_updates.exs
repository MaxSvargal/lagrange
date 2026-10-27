defmodule Lagrange.Repo.Migrations.ChurnTablesLeaveRoomForHotUpdates do
  @moduledoc """
  Room on each page for heap-only updates, and vacuum and analyze thresholds
  sized to the recent rows these tables churn. Pages written from here on; no
  rewrite.
  """
  use Ecto.Migration

  @fillfactor ~w(agent_runs agent_run_stages agent_decision_gates)
  @vacuumed ~w(agent_runs agent_run_stages agent_run_events)
  @scale_factors ~w(autovacuum_vacuum_scale_factor autovacuum_analyze_scale_factor)

  def up do
    for table <- @fillfactor, do: execute("ALTER TABLE #{table} SET (fillfactor = 90)")

    for table <- @vacuumed do
      execute(
        "ALTER TABLE #{table} SET (#{Enum.map_join(@scale_factors, ", ", &"#{&1} = 0.02")})"
      )
    end
  end

  def down do
    for table <- @vacuumed do
      execute("ALTER TABLE #{table} RESET (#{Enum.join(@scale_factors, ", ")})")
    end

    for table <- @fillfactor, do: execute("ALTER TABLE #{table} RESET (fillfactor)")
  end
end
