defmodule Axonn.Engine.Workers.BackfillAttachments do
  @moduledoc """
  Gives every run holding an environment or a sandbox in its columns its
  hosting attachment (`agents/FR-435`): batches of 5,000 by run id, each
  batch re-enqueuing the next until none is left. A run already attached is
  skipped, so a second pass writes nothing. A run still admitted gets a
  reservation, taken up at its start. An ended run is detached at its end; a
  cancelled run whose release had not finished stays due for the sweep, and
  any other is released.
  """
  use Oban.Worker, queue: :stages, max_attempts: 3

  alias Axonn.Engine
  alias Axonn.Engine.Workspace

  @batch 5_000
  @terminal [:completed, :failed, :cancelled, :expired]

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    limit = args["limit"] || @batch

    with {:ok, runs} <- runs(args["after_id"], limit),
         {:ok, _written} <- backfill(runs) do
      if length(runs) == limit,
        do: Oban.insert(new(%{"after_id" => List.last(runs).id, "limit" => args["limit"]}))

      :ok
    end
  end

  @doc "Runs every batch to completion in the caller's process; answers the attachments it wrote."
  @spec drain(pos_integer()) :: non_neg_integer()
  def drain(limit \\ @batch), do: drain(nil, limit, 0)

  defp drain(after_id, limit, written) do
    with {:ok, [_ | _] = runs} <- runs(after_id, limit),
         {:ok, count} <- backfill(runs) do
      drain(List.last(runs).id, limit, written + count)
    else
      {:ok, []} -> written
      {:error, reason} -> raise ArgumentError, "attachment backfill failed: #{inspect(reason)}"
    end
  end

  defp runs(after_id, limit),
    do:
      Engine.list_runs_holding_environment_columns(%{after_id: after_id, limit: limit},
        authorize?: false
      )

  defp backfill([]), do: {:ok, 0}

  defp backfill(runs),
    do: Workspace.backfill_holders(Enum.map(runs, &attachment/1), authorize?: false)

  @doc "The attachment a run's columns describe."
  @spec attachment(map()) :: map()
  def attachment(run) do
    run
    |> Map.take([:environment_id, :sandbox_ref, :start_commit_sha, :migrations_before, :restore])
    |> Map.merge(%{
      owner_ref: run.tenant_id,
      holder_ref: run.id,
      provisioned?: run.sandbox_provisioned_by_run? == true
    })
    |> Map.merge(attached(run))
    |> Map.merge(ending(run))
  end

  defp attached(%{state: :admitted}), do: %{}
  defp attached(run), do: %{attached_at: run.started_at || run.admitted_at || run.inserted_at}

  defp ending(%{state: state} = run) when state in @terminal do
    detached_at = run.terminated_at || run.updated_at

    if state == :cancelled and is_nil(run.released_at) and not is_nil(run.sandbox_ref) do
      attempts = run.release_attempts || 0

      %{
        detached_at: detached_at,
        release_attempts: attempts,
        release_retry_at: if(attempts == 0, do: detached_at, else: run.release_retry_at),
        release_failure: run.release_failure
      }
    else
      %{detached_at: detached_at, released_at: run.released_at || detached_at}
    end
  end

  defp ending(_live), do: %{}
end
