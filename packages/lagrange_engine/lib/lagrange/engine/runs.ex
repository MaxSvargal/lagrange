defmodule Lagrange.Engine.Runs do
  @moduledoc """
  The run operations a product calls without naming a worker.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Workers.RunReconcileWorker

  @doc """
  Enqueues one pass of the run reconcile sweep, the job the engine also
  schedules every minute. `opts` are `Oban.Job.new/2` options.
  """
  @spec reconcile(keyword()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def reconcile(opts \\ []), do: %{} |> RunReconcileWorker.new(opts) |> Oban.insert()
end
