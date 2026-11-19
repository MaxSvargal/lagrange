defmodule Lagrange.Observability.Workers.Fold do
  @moduledoc "Folds each minute's new batches into the source rollups (`observability/FR-018`)."
  use Oban.Worker, queue: :observability, unique: [period: 60]

  @impl Oban.Worker
  def perform(_job) do
    _folded = Lagrange.Observability.Fold.run()
    :ok
  end
end
