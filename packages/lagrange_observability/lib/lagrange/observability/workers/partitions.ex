defmodule Lagrange.Observability.Workers.Partitions do
  @moduledoc """
  Keeps the batch day partitions ahead of time, drops the days past the raw
  retention (`observability/FR-017`) and prunes the source and hour rollups
  past theirs (`observability/FR-018`).
  """
  use Oban.Worker, queue: :observability, unique: [period: 3600]

  @impl Oban.Worker
  def perform(_job) do
    _days = Lagrange.Observability.Partitions.run()
    Lagrange.Observability.Fold.prune()
  end
end
