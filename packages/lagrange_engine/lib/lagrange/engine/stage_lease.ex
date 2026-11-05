defmodule Lagrange.Engine.StageLease do
  @moduledoc """
  The stage lease on `Lagrange.Engine.Run`: who is
  running the run's live stage, and until when.

  A holder (`node()/boot id`, `Lagrange.Engine.StageRunner`) takes the lease
  before it starts a stage, renews it while the stage runs, and releases it
  when the stage settles. A lease nobody renews lapses, and the lapsed-stage
  sweep resumes the run from its last settled stage.

  ⚠️ Query-based bulk updates only: Ash drops the filter clauses a loaded
  record answers, so a stale record would take a live lease.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Engine.Run

  @typedoc "A holder: `node()/boot id`."
  @type holder :: String.t()

  @doc """
  Takes the lease on `run_id` for `holder`. `:ok`, or `{:error, :held}` while
  the run is not running or another holder's lease is live.
  """
  @spec take(Ecto.UUID.t(), holder()) :: :ok | {:error, :held}
  def take(run_id, holder) do
    case update(run_id, :take_stage_lease, %{holder: holder}) do
      1 -> :ok
      0 -> {:error, :held}
    end
  end

  @doc "Moves `holder`'s lease on `run_id` forward; `false` when another holder has it."
  @spec renew(Ecto.UUID.t(), holder()) :: boolean()
  def renew(run_id, holder), do: update(run_id, :renew_stage_lease, %{holder: holder}) == 1

  @doc """
  Renews every lease `holder` has on `run_ids` in one statement; returns the
  ids it renewed.
  """
  @spec renew_all([Ecto.UUID.t()], holder()) :: [Ecto.UUID.t()]
  def renew_all([], _holder), do: []

  def renew_all(run_ids, holder) do
    Run
    |> Ash.Query.filter(id in ^run_ids)
    |> bulk_records(:renew_stage_lease, %{holder: holder})
    |> Enum.map(& &1.id)
  end

  @doc """
  Ends every lease `holder` has now, keeping the holder, so the lapsed-stage
  sweep resumes those stages without waiting out their window. Returns how
  many.
  """
  @spec expire_all(holder()) :: non_neg_integer()
  def expire_all(holder) do
    Run
    |> Ash.Query.filter(stage_lease_holder == ^holder)
    |> bulk(:expire_stage_lease, %{holder: holder})
  end

  @doc """
  Of `run_ids`, the ones whose lease a holder other than `holder` has now,
  live or not.
  """
  @spec held_by_others([Ecto.UUID.t()], holder()) :: [Ecto.UUID.t()]
  def held_by_others([], _holder), do: []

  def held_by_others(run_ids, holder) do
    Run
    |> Ash.Query.filter(
      id in ^run_ids and not is_nil(stage_lease_holder) and stage_lease_holder != ^holder
    )
    |> Ash.Query.select([:id])
    |> Ash.read!(authorize?: false)
    |> Enum.map(& &1.id)
  end

  @doc "Releases `holder`'s lease on `run_id`; a lease another holder has is left alone."
  @spec release(Ecto.UUID.t(), holder()) :: :ok
  def release(run_id, holder) do
    Run
    |> Ash.Query.filter(id == ^run_id and stage_lease_holder == ^holder)
    |> bulk(:release_stage_lease, %{})

    :ok
  end

  defp update(run_id, action, input) do
    Run
    |> Ash.Query.filter(id == ^run_id)
    |> bulk(action, input)
  end

  defp bulk(query, action, input), do: length(bulk_records(query, action, input))

  defp bulk_records(query, action, input) do
    %Ash.BulkResult{status: :success, records: records} =
      Ash.bulk_update!(query, action, input,
        strategy: :atomic,
        return_records?: true,
        return_errors?: true,
        authorize?: false
      )

    records
  end
end
