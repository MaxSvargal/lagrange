defmodule Lagrange.Engine.Workers.RestoreWorker do
  @moduledoc "Restores a failed run's workspace (`agents/FR-335`); see `Lagrange.Engine.Restore`."
  @moduledoc tier: :internal
  use Oban.Worker, queue: :stages, max_attempts: 3, unique: [keys: [:run_id]]

  @doc false
  def job(run_id), do: new(%{"run_id" => run_id})

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"run_id" => run_id}}) do
    Lagrange.Engine.Restore.run(run_id)
    :ok
  end
end
