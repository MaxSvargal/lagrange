defmodule Lagrange.Tenancy.Workers.BackfillContentKey do
  @moduledoc """
  Fills the `tenant_id` of a run's child rows from the run, a batch at a time
  (`tenancy/FR-016`).

  One job per table. Each job fills 5,000 rows in one transaction, ordered by
  the table's primary key, and queues its successor until no null remains.
  """
  @moduledoc tier: :internal
  use Oban.Worker, queue: :content_backfill, max_attempts: 20

  @batch 5_000

  @tables %{
    "engine_run_events" => "id",
    "engine_run_directives" => "id",
    "engine_stages" => "id",
    "engine_stage_tool_counts" => "id",
    "engine_run_cursors" => "run_id",
    "engine_run_walls" => "id"
  }

  @doc "The tables this worker fills."
  @spec tables() :: [String.t()]
  def tables, do: @tables |> Map.keys() |> Enum.sort()

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"table" => table} = args}) when is_map_key(@tables, table) do
    batch = Map.get(args, "batch", @batch)

    case fill(table, batch) do
      {:ok, ^batch} -> args |> new() |> Oban.insert() |> done()
      {:ok, _fewer} -> :ok
    end
  end

  defp done({:ok, _job}), do: :ok
  defp done({:error, reason}), do: {:error, reason}

  @doc "Fills one batch of `table` from its runs; returns the number of rows filled."
  @spec fill(String.t(), pos_integer()) :: {:ok, non_neg_integer()}
  def fill(table, batch \\ @batch) when is_map_key(@tables, table) do
    pk = Map.fetch!(@tables, table)

    %{num_rows: count} =
      Lagrange.Resource.repo().query!(
        """
        UPDATE #{table} AS t SET tenant_id = r.tenant_id
        FROM engine_runs AS r
        WHERE r.id = t.run_id
          AND t.#{pk} IN (
            SELECT #{pk} FROM #{table} WHERE tenant_id IS NULL ORDER BY #{pk} LIMIT $1
          )
        """,
        [batch]
      )

    {:ok, count}
  end
end
