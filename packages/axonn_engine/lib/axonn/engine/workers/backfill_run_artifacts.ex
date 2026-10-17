defmodule Axonn.Engine.Workers.BackfillRunArtifacts do
  @moduledoc """
  Gives every run that holds a brief, shape, design request or plan revision
  in a column
  the artifact of its type (`agents/FR-435`): batches of 5,000
  by run id, each batch re-enqueuing the next until none is left. A run
  that already has the artifact is skipped, so a second pass writes
  nothing.
  """
  use Oban.Worker, queue: :stages, max_attempts: 3

  require Ash.Query
  require Logger

  alias Axonn.Engine
  alias Axonn.Engine.Artifact
  alias Axonn.Engine.Artifacts

  @batch 5_000
  @columns [
    settled_brief: :brief,
    shape: :shape,
    design_request: :design_request,
    product_plan: :project_plan_id
  ]

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    with {:ok, last_id} <- batch(args["after_id"], args["limit"] || @batch) do
      if last_id, do: Oban.insert(new(%{"after_id" => last_id, "limit" => args["limit"]}))
      :ok
    end
  end

  @doc "Runs every batch to completion in the caller's process; answers the runs it visited."
  @spec drain(pos_integer()) :: non_neg_integer()
  def drain(limit \\ @batch), do: drain(nil, limit, 0)

  defp drain(after_id, limit, visited) do
    case runs(after_id, limit) do
      {:ok, []} ->
        visited

      {:ok, runs} ->
        backfill(runs)
        drain(List.last(runs).id, limit, visited + length(runs))

      {:error, reason} ->
        raise ArgumentError, "run artifact backfill failed: #{inspect(reason)}"
    end
  end

  defp batch(after_id, limit) do
    with {:ok, runs} <- runs(after_id, limit) do
      backfill(runs)
      {:ok, if(length(runs) == limit, do: List.last(runs).id)}
    end
  end

  defp runs(after_id, limit),
    do:
      Engine.list_runs_lacking_fact_artifacts(%{after_id: after_id, limit: limit},
        authorize?: false
      )

  defp backfill([]), do: :ok

  defp backfill(runs) do
    held = held(Enum.map(runs, & &1.id))

    for run <- runs,
        {type, column} <- @columns,
        not is_nil(Map.get(run, column)),
        not MapSet.member?(held, {run.id, type}) do
      case Artifacts.record_durable(run, run, type) do
        {:ok, _recorded} ->
          :ok

        {:error, reason} ->
          Logger.warning("run #{run.id}: #{type} not backfilled: #{inspect(reason)}")
      end
    end

    :ok
  end

  defp held(run_ids) do
    types = Keyword.keys(@columns)

    Artifact
    |> Ash.Query.filter(run_id in ^run_ids and type in ^types)
    |> Ash.Query.select([:run_id, :type])
    |> Ash.read!(authorize?: false)
    |> MapSet.new(&{&1.run_id, &1.type})
  end
end
