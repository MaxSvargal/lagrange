defmodule Lagrange.Repo.Migrations.RetirePruneWorkers do
  @moduledoc """
  Drops the waiting jobs of the three prune workers that each table's
  scheduled `:prune` action replaced. `down/0` leaves the jobs table alone.
  """
  use Ecto.Migration

  @retired ~w(
    Lagrange.Accounts.Workers.PruneIdempotencyKeys
    Lagrange.Effects.Workers.PruneRuns
    Axonn.Routing.Workers.PruneAuthorizationRecords
  )

  @doc "The worker names whose jobs this migration drops."
  def retired, do: @retired

  def up do
    execute("""
    DELETE FROM oban_jobs
    WHERE worker IN (#{Enum.map_join(@retired, ", ", &"'#{&1}'")})
      AND state IN ('available', 'scheduled', 'retryable')
    """)
  end

  def down, do: :ok
end
