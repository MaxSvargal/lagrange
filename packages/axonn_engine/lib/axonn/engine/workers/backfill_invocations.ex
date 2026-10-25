defmodule Axonn.Engine.Workers.BackfillInvocations do
  @moduledoc """
  Gives every stage holding an account in its columns one `:backfill`
  invocation carrying that account (`agents/FR-436`): batches of 5,000 by
  stage id, each batch re-enqueuing the next until none is left. A stage
  with any invocation is skipped, so a second pass writes nothing.
  """
  @moduledoc tier: :internal
  use Oban.Worker, queue: :stages, max_attempts: 3

  alias Axonn.Engine
  alias Axonn.Engine.Invocation

  @batch 5_000
  @figures [
    :input_tokens,
    :output_tokens,
    :cache_read_tokens,
    :cache_write_tokens,
    :turns,
    :tool_calls,
    :duration_ms,
    :cost_usd
  ]

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    limit = args["limit"] || @batch

    with {:ok, stages} <- stages(args["after_id"], limit),
         :ok <- backfill(stages) do
      if length(stages) == limit,
        do: Oban.insert(new(%{"after_id" => List.last(stages).id, "limit" => args["limit"]}))

      :ok
    end
  end

  @doc "Runs every batch to completion in the caller's process; answers the stages it visited."
  @spec drain(pos_integer()) :: non_neg_integer()
  def drain(limit \\ @batch), do: drain(nil, limit, 0)

  defp drain(after_id, limit, visited) do
    with {:ok, [_ | _] = stages} <- stages(after_id, limit),
         :ok <- backfill(stages) do
      drain(List.last(stages).id, limit, visited + length(stages))
    else
      {:ok, []} -> visited
      {:error, reason} -> raise ArgumentError, "invocation backfill failed: #{inspect(reason)}"
    end
  end

  defp stages(after_id, limit),
    do:
      Engine.list_stages_lacking_invocations(%{after_id: after_id, limit: limit},
        authorize?: false
      )

  defp backfill([]), do: :ok

  defp backfill(stages) do
    stages
    |> Enum.map(&invocation/1)
    |> Ash.bulk_create(Invocation, :record,
      authorize?: false,
      return_errors?: true,
      stop_on_error?: true
    )
    |> case do
      %Ash.BulkResult{status: :success} -> :ok
      %Ash.BulkResult{errors: errors} -> {:error, errors}
    end
  end

  defp invocation(stage) do
    stage
    |> Map.take(@figures)
    |> Map.merge(%{
      run_id: stage.run_id,
      stage_id: stage.id,
      executor_id: "backfill",
      version: "backfill",
      operation: "backfill",
      request_key: "backfill:#{stage.id}",
      origin: :backfill,
      outcome: if(stage.outcome in [nil, :ok], do: :ok, else: :failed),
      reported?: stage.unreported != true,
      started_at: stage.started_at || stage.inserted_at
    })
  end
end
