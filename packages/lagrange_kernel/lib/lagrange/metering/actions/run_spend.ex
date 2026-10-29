defmodule Lagrange.Metering.Actions.RunSpend do
  @moduledoc """
  What a run has spent (`metering/FR-035`), in one aggregate over
  `consumption_records_by_run`: the larger of what its calls settled at and
  what the ledger priced, a call the ledger could not meter counted at its
  stage's open reservation.
  """
  @moduledoc tier: :internal

  @sql """
  SELECT GREATEST(
    $2::numeric,
    COALESCE(SUM(c.amount) FILTER (WHERE c.measurement IS DISTINCT FROM 'unmeterable'), 0)
    + COALESCE((
        SELECT SUM(s.reserved_usd)
        FROM engine_stages AS s
        WHERE s.run_id = $3::uuid
          AND s.id::text IN (
            SELECT u.stage_ref FROM consumption_records AS u
            WHERE u.run_ref = $1 AND u.measurement = 'unmeterable'
          )
      ), 0)
  )
  FROM consumption_records AS c
  WHERE c.run_ref = $1
  """

  @spec run(%{id: Ash.UUID.t(), spent_usd: Decimal.t()}) :: {:ok, Decimal.t()} | {:error, term()}
  def run(%{id: run_id, spent_usd: settled}) do
    with {:ok, uuid} <- Ecto.UUID.dump(run_id),
         {:ok, %{rows: [[spend]]}} <-
           Lagrange.Resource.repo().query(@sql, [run_id, settled, uuid]) do
      {:ok, spend || settled}
    else
      :error -> {:error, {:not_a_run_id, run_id}}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc false
  def sql, do: @sql
end
